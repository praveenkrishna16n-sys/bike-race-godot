// Self-check for the relay: a host and two riders in one room. Checks the room list, ids, join/leave notices,
// forwarding by target, and that everyone is dropped when the host leaves.
// usage: node test.mjs [http://127.0.0.1:8787]
const base = process.argv[2] || "http://127.0.0.1:8787";
const ws = base.replace(/^http/, "ws");
const assert = (ok, what) => { if (!ok) { console.error("FAIL:", what); process.exit(1); } console.log("ok  ", what); };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

function open(path) {
	const sock = new WebSocket(ws + path);
	sock.binaryType = "arraybuffer";
	sock.texts = [];
	sock.bins = [];
	sock.onmessage = (e) => (typeof e.data === "string" ? sock.texts : sock.bins).push(e.data);
	return new Promise((res, rej) => { sock.onopen = () => res(sock); sock.onerror = rej; });
}
const frame = (target, text) => {
	const body = new TextEncoder().encode(text);
	const out = new Uint8Array(4 + body.length);
	new DataView(out.buffer).setInt32(0, target, true);
	out.set(body, 4);
	return out;
};
const read = (buf) => [new DataView(buf).getInt32(0, true), new TextDecoder().decode(new Uint8Array(buf).subarray(4))];

const host = await open("/host");
await wait(300);
const welcome = JSON.parse(host.texts[0]).welcome;
assert(welcome.id === 1 && /^[A-Z]{4}$/.test(welcome.code), `host is peer 1 of room ${welcome.code}`);
host.send(JSON.stringify({ info: { name: "Test race", players: 1 } }));
await wait(300);
let rooms = await (await fetch(base + "/rooms")).json();
assert(rooms.some((r) => r.code === welcome.code && r.name === "Test race"), "room is listed");

const a = await open(`/join?code=${welcome.code}`);
const b = await open(`/join?code=${welcome.code}`);
await wait(300);
const ida = JSON.parse(a.texts[0]).welcome.id, idb = JSON.parse(b.texts[0]).welcome.id;
assert(ida >= 2 && idb >= 2 && ida !== idb, `riders got ids ${ida} and ${idb}`);
assert(JSON.parse(a.texts[1]).join === 1, "rider is told the host is there");
assert(host.texts.slice(1).map((t) => JSON.parse(t).join).sort().join() === [ida, idb].sort().join(), "host is told both riders joined");

a.send(frame(1, "from a"));
host.send(frame(idb, "to b only"));
host.send(frame(0, "to all"));
host.send(frame(-ida, "all but a"));
await wait(300);
assert(host.bins.length === 1 && read(host.bins[0]).join() === `${ida},from a`, "rider -> host, tagged with the rider's id");
assert(a.bins.map((x) => read(x)[1]).join("|") === "to all", "rider a got only 'to all'");
assert(b.bins.map((x) => read(x)[1]).join("|") === "to b only|to all|all but a", "rider b got its three");
assert(read(b.bins[0])[0] === 1, "frames from the host are tagged 1");

a.close();
await wait(300);
assert(host.texts.some((t) => JSON.parse(t).leave === ida), "host is told when a rider leaves");
const bClosed = new Promise((r) => (b.onclose = () => r(true)));
host.close();
assert(await Promise.race([bClosed, wait(2000).then(() => false)]), "riders are dropped when the host leaves");
await wait(300);
rooms = await (await fetch(base + "/rooms")).json();
assert(!rooms.some((r) => r.code === welcome.code), "room is gone from the list");
const refused = await open("/join?code=ZZZZ").then((s) => { s.close(); return false; }, () => true);
assert(refused, "joining a room that doesn't exist is refused");
console.log("RELAY OK");
