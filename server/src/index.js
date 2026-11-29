// Online rooms for LAN Bike Race: a list of open rooms, and a relay that passes each room's game messages
// between its players over secure WebSockets. The host's game still referees the race; this only forwards.
//
//   GET  /rooms              -> [{code, name, players, max}] open rooms
//   WS   /host               -> become host (peer 1) of a new room; first message back: {"welcome":{"id":1,"code":"ABCD"}}
//   WS   /join?code=ABCD     -> join a room; first message back: {"welcome":{"id":N}} (then {"join":1} = host is there)
//
// Game data are binary frames. From a player: [int32 LE target][payload], where the target is a peer id, 0 for
// everyone else, or -id for everyone except id. To a player: [int32 LE sender][payload].
// Control messages are JSON text: the host sends {"info":{"name":..,"players":..}} to update the room list; the
// server tells the host {"join":id} / {"leave":id}, and closes everyone's socket when the host leaves.

const MAX_RIDERS = 8;
const STALE_MS = 30_000; // a room not refreshed for this long is gone from the list

export default {
	async fetch(request, env) {
		const url = new URL(request.url);
		const cors = { "Access-Control-Allow-Origin": "*", "Cache-Control": "no-store" };
		if (url.pathname === "/rooms") {
			const list = await env.LOBBY.get(env.LOBBY.idFromName("lobby")).fetch("https://lobby/list");
			return new Response(await list.text(), { headers: { ...cors, "Content-Type": "application/json" } });
		}
		if (request.headers.get("Upgrade") !== "websocket") {
			return new Response("LAN Bike Race online rooms", { headers: cors });
		}
		if (url.pathname === "/host") {
			for (let tries = 0; tries < 5; tries++) { // pick an unused code
				const code = randomCode();
				const room = env.ROOM.get(env.ROOM.idFromName(code));
				const res = await room.fetch(`https://room/host?code=${code}`, request);
				if (res.status !== 409) return res;
			}
			return new Response("busy, try again", { status: 503 });
		}
		if (url.pathname === "/join") {
			const code = (url.searchParams.get("code") || "").toUpperCase();
			if (!/^[A-Z]{4}$/.test(code)) return new Response("bad code", { status: 400 });
			return env.ROOM.get(env.ROOM.idFromName(code)).fetch(`https://room/join?code=${code}`, request);
		}
		return new Response("not found", { status: 404 });
	},
};

function randomCode() {
	const letters = "ABCDEFGHJKLMNPQRSTUVWXYZ"; // no I or O: easy to read out
	let code = "";
	for (let i = 0; i < 4; i++) code += letters[Math.floor(Math.random() * letters.length)];
	return code;
}

// One room: its host and riders' sockets, and the forwarding between them.
export class Room {
	constructor(state, env) {
		this.env = env;
		this.code = "";
		this.peers = new Map(); // id -> WebSocket
		this.nextId = 2;
		this.info = { name: "Online race", players: 1 };
	}

	async fetch(request) {
		const url = new URL(request.url);
		const host = url.pathname === "/host";
		if (host && this.peers.size > 0) return new Response("taken", { status: 409 });
		if (!host && !this.peers.has(1)) return new Response("no such room", { status: 404 });
		if (!host && this.peers.size >= MAX_RIDERS) return new Response("room full", { status: 403 });
		this.code = url.searchParams.get("code");
		const [client, server] = Object.values(new WebSocketPair());
		server.accept();
		const id = host ? 1 : this.nextId++;
		this.peers.set(id, server);
		server.send(JSON.stringify({ welcome: host ? { id, code: this.code } : { id } }));
		if (!host) {
			server.send(JSON.stringify({ join: 1 })); // a rider only ever talks to the host
			this.peers.get(1)?.send(JSON.stringify({ join: id }));
		}
		server.addEventListener("message", (e) => this.onMessage(id, e.data));
		server.addEventListener("close", () => this.onLeave(id));
		server.addEventListener("error", () => this.onLeave(id));
		if (host) await this.publish();
		return new Response(null, { status: 101, webSocket: client });
	}

	async onMessage(from, data) {
		if (typeof data !== "string" && typeof data.arrayBuffer === "function") data = await data.arrayBuffer(); // some clients send Blobs
		if (typeof data === "string") {
			if (from !== 1) return; // only the host describes the room
			try {
				const msg = JSON.parse(data);
				if (msg.info) {
					this.info = { name: String(msg.info.name || "Online race").slice(0, 32), players: Number(msg.info.players) || 1 };
					this.publish();
				}
			} catch {}
			return;
		}
		const bytes = new Uint8Array(data);
		if (bytes.length < 4) return;
		const target = new DataView(bytes.buffer, bytes.byteOffset).getInt32(0, true);
		const out = new Uint8Array(bytes.length);
		new DataView(out.buffer).setInt32(0, from, true);
		out.set(bytes.subarray(4), 4);
		if (from !== 1) { // riders only reach the host; the host relays to the others itself
			this.peers.get(1)?.send(out);
			return;
		}
		for (const [id, ws] of this.peers) {
			if (id === from) continue;
			if (target > 0 && id !== target) continue;
			if (target < 0 && id === -target) continue;
			try { ws.send(out); } catch {}
		}
	}

	async onLeave(id) {
		if (!this.peers.has(id)) return;
		this.peers.delete(id);
		if (id === 1) { // host gone: the race is over for everyone
			for (const ws of this.peers.values()) try { ws.close(1000, "host left"); } catch {}
			this.peers.clear();
			this.nextId = 2;
			await this.env.LOBBY.get(this.env.LOBBY.idFromName("lobby")).fetch(`https://lobby/remove?code=${this.code}`);
			return;
		}
		this.peers.get(1)?.send(JSON.stringify({ leave: id }));
	}

	publish() {
		const room = { code: this.code, name: this.info.name, players: this.peers.size, max: MAX_RIDERS };
		return this.env.LOBBY.get(this.env.LOBBY.idFromName("lobby")).fetch("https://lobby/update", { method: "POST", body: JSON.stringify(room) });
	}
}

// The list of open rooms (one instance for everyone).
export class Lobby {
	constructor() {
		this.rooms = new Map(); // code -> {code, name, players, max, seen}
	}

	async fetch(request) {
		const url = new URL(request.url);
		const now = Date.now();
		if (url.pathname === "/update") {
			const room = await request.json();
			this.rooms.set(room.code, { ...room, seen: now });
		} else if (url.pathname === "/remove") {
			this.rooms.delete(url.searchParams.get("code"));
		}
		for (const [code, room] of this.rooms) if (now - room.seen > STALE_MS) this.rooms.delete(code);
		const list = [...this.rooms.values()].map(({ seen, ...room }) => room);
		return new Response(JSON.stringify(list));
	}
}
