// The lich in M4's hall: the 25k version and the 9k one for the game camera side by side, from M1's camera, at the suite's graphics levels.
// The hall is read from the suite's own m4.json, as libwgf/m4's Room, Lights and Flames read it (without its opening walls).
import createWgfHost from "./wgf-host.js";
import { AlphaMode, App, Asset, Behavior, Camera3d, Color, Emitter3d, Layer3d, Layer3dTonemap, Light, LightType, LightVolume, Loop, Mesh, Model, Render,
    Resource, ResourceStatus, SceneFile, Texture, Window, WindowFlag, attach } from "./wgf-typed.js";

const query = new URLSearchParams(location.search);
const state = { show: query.get("show") ?? "both", cam: query.get("cam") ?? "play", q: query.get("q") ?? "medium" };
const [keep, graphics] = await Promise.all(["m4", "graphics"].map((n) => fetch(`assets/${n}.json`).then((r) => r.json())));
if (!["both", "full", "lite"].includes(state.show)) state.show = "both"; // links to the older versions
const level = graphics.levels[state.q];
attach(await createWgfHost({ canvas: document.getElementById("canvas"),
    printErr: (t) => (/^\[(ERROR|FATAL|WARN)/.test(t) ? console.error : console.log)(t) }));

const color = (h, a = 255) => Color.make(...[1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16)), a);
const YAW = Math.PI / 4, RX = Math.SQRT1_2, RZ = -Math.SQRT1_2; // facing the camera; the way right on the screen
const HOME = [0, 0, 1];
let effects, layer, camera, own, game, lite, fire, wicks, hall = [], torches = [], candles = [], zombies = [], liches = [];
let ready = false, act = null, moving = false, way = 0, pace = 0, hold = null, t = 0, fed = 0, frames = 0, since = 0, spent = 0;

function model(path, x, y, z, yaw) {
    const mesh = Mesh.create(path), m = Model.create(mesh);
    Resource.release(mesh);
    m.setPosition(x, y, z); m.setRotation(0, yaw, 0); m.setMaxLights(level.hall_lights); m.setMaxShadows(level.max_shadows); m.setParent(layer);
    return m;
}
function flames(tex, max, ...[a, b, from, to, speed]) {
    const e = Emitter3d.create();
    e.setParent(layer); e.setTexture(tex); e.setLife(a, b); e.setSize(from, to, 0.3); e.setMax(max);
    e.setColor(Color.make(255, 190, 90, 200), Color.make(255, 60, 10, 0)); e.setVelocity(0, speed, 0, 0.25, 0.4); e.setAlphaMode(AlphaMode.ADD, 0);
    return e;
}
function init() {
    Asset.setHost("assets");
    Render.setClearColor(color(keep.background));
    Render.set3dScale(level.scale);
    camera = Camera3d.create(); camera.setFov(0.87); camera.setClip(0.3, 120);
    layer = Layer3d.create(); layer.setCamera(camera); layer.setTonemap(Layer3dTonemap.NEUTRAL, keep.exposure);
    layer.setAmbient(color(keep.ambient.color), keep.ambient.intensity);
    if (state.q !== "low") { layer.setBloom(keep.bloom.strength); layer.setBloomThreshold(keep.bloom.threshold); layer.setBloomRadius(keep.bloom.radius); }

    const f = keep.floor;
    for (let x = f.from[0]; x <= f.to[0]; x += f.size) for (let z = f.from[2]; z <= f.to[2]; z += f.size) model(`keep/${f.piece}.gltf`, x, f.from[1], z, 0).setShadowCasting(false);
    for (const p of keep.walls) model(`keep/${p.piece}.gltf`, ...p.at, p.yaw_degrees * Math.PI / 180).setShadowCasting(false);
    for (const p of keep.props) {
        const yaw = p.yaw_degrees * Math.PI / 180, m = model(`keep/${p.piece}.gltf`, ...p.at, yaw), burning = keep.flames[p.piece];
        if (!burning) continue;
        m.setShadowCasting(false);
        for (const [a, b, c] of burning) (p.piece === "Torch_Metal" ? torches : candles).push([p.at[0] + a * Math.cos(yaw) + c * Math.sin(yaw), p.at[1] + b, p.at[2] - a * Math.sin(yaw) + c * Math.cos(yaw)]);
    }
    const h = keep.hero_light;
    own = Light.create(LightType.SPOT); own.setSpotCone(...h.cone); own.lookAt(0, -1, 0, 0, 0, -1); own.setColor(color(h.color)); own.setRange(h.range + 2);
    own.setIntensity(h.intensity * 1.6); own.setPriority(1); own.setShadowCasting(true); own.setShadowMapSize(level.shadowmap); own.setParent(layer);
    own.setPosition(HOME[0] + h.offset[0], h.offset[1] + 2, HOME[2] + h.offset[2]);
    for (const d of keep.lights) {
        const l = Light.create(LightType.POINT); l.setColor(color(d.color)); l.setRange(d.range); l.setPosition(...d.at); l.setParent(layer); hall.push({ l, d });
    }
    const glow = Texture.create("keep/Glow.png"); effects = SceneFile.create("effects/lich.scene");
    fire = flames(glow, torches.length * 40, 0.35, 0.6, 0.34, 0.05, 1.1); wicks = flames(glow, Math.max(8, candles.length * 8), 0.18, 0.28, 0.085, 0.02, 0.28);

    for (const name of ["lich", "lich_low"]) {
        const m = model(`models/lich/${name}.glb`, 0, 0, 0, YAW), shadow = Mesh.create(`models/lich/${name.replace("lich", "lich_shadow")}.glb`);
        m.setShadowMesh(shadow); Resource.release(shadow);
        const light = (hex, range) => { const l = Light.create(LightType.POINT); l.setColor(color(hex)); l.setRange(range); l.setIntensity(0); l.setParent(layer); return l; }; // no priority: bright they win their place among a piece's 8 lights by strength, and dim they don't take a spell's
        const blaze = flames(glow, 700, 0.28, 0.55, 0.24, 0.03, 0.95), core = flames(glow, 400, 0.14, 0.28, 0.13, 0.02, 0.7);
        blaze.setColor(Color.make(125, 215, 30, 210), Color.make(25, 90, 5, 0)); blaze.setSpawnSphere(0.06);
        core.setColor(Color.make(225, 255, 130, 220), Color.make(110, 200, 20, 0)); core.setSpawnSphere(0.035);
        blaze.setEmitting(false); core.setEmitting(false);
        const ring = flames(glow, 2400, 0.28, 0.62, 0.5, 0.06, 1.5); ring.setEmitting(false);
        ring.setColor(Color.make(150, 225, 40, 230), Color.make(25, 90, 5, 0));
        liches.push({ m, ring, soul: light("#9be02c", 3.6), gleam: light("#9be02c", 6), blaze, core, shard: null, staff: null, burning: false, shown: true, side: 0, dim: 1, seen: {}, swinging: false }); // its staff's light; the shard's joint, its fire and its light
    }
    [game, lite] = liches.map((l) => l.m); Resource.release(glow);
    const clips = Mesh.create("models/universal/male/Animations.glb");
    [[-3.6, -.4], [3.4, 0], [-2.7, 1.9], [2.6, 2.1], [-4.4, 1.2], [4.5, 1.5]].forEach(([r, near], i) => {
        const z = model(`models/universal/male/${i % 2 ? "Wizard" : "Peasant"}.glb`, HOME[0] + r * RX + near * .7, 0, HOME[2] + r * RZ + near * .7, YAW + (i * 1.3 % 1 - .5));
        z.setMaskTint(color(["#7d8a74", "#8a8078", "#6f7c80"][i % 3])); z.setAnimations(clips); zombies.push(z);
    });
    Resource.release(clips);
    place();
}
function place() {
    liches.forEach((l, i) => {
        l.side = state.show === "both" ? (i ? 1.45 : -1.45) : 0;
        l.shown = state.show === "both" || state.show === (i ? "lite" : "full"); l.m.setVisible(l.shown);
    });
    stand();
    document.querySelectorAll("[data-k]").forEach((g) => g.querySelectorAll("button").forEach((b) => b.setAttribute("aria-pressed", b.dataset.v === state[g.dataset.k])));
}
// He glides round a ring that starts and ends where he stands, facing the way he goes. An attack stops him where he is.
const RING = 1.2, SPEED = 1.9, fx = Math.sin(YAW), fz = Math.cos(YAW), rx = Math.cos(YAW), rz = -Math.sin(YAW);
function stand() {
    const c = Math.cos(way), s = Math.sin(way), yaw = Math.atan2(rx * s + fx * c, rz * s + fz * c);
    for (const l of liches) {
        l.m.setPosition(HOME[0] + l.side * RX + RING * (rx * (1 - c) + fx * s), 0, HOME[2] + l.side * RZ + RING * (rz * (1 - c) + fz * s)); l.m.setRotation(0, yaw, 0);
    }
}
function glide(dt) {
    const go = moving || way > 0; pace += ((go && !act ? 1 : 0) - pace) * Math.min(1, dt * 6);
    if (!go) return;
    way += pace * SPEED / RING * dt;
    if (way >= 2 * Math.PI) { way -= 2 * Math.PI; if (!moving) { way = 0; pace = 0; if (!act) play("idle", .35, true); } }
    stand();
}
const play = (name, fade, loop) => { for (const { m } of liches) { m.playAnimation(m.findAnimation(name), fade, loop); } };
// The hall's still lights are baked where the level has it, as m4's Lights does: dozens reach one piece of the floor, which takes 8, and which 8 changed as the spells went by.
let baked = false;
function bake() {
    if (level.hall_bake !== "on") return;
    const f = keep.floor, high = 4, box = LightVolume.create(f.to[0] - f.from[0] + f.size, high, f.to[2] - f.from[2] + f.size, .5);
    box.setPosition((f.from[0] + f.to[0]) / 2, f.from[1] + high / 2, (f.from[2] + f.to[2]) / 2); box.setParent(layer);
    const still = hall.filter(({ d }) => !d.path);
    for (const { l, d } of still) { l.setBaked(true); l.setIntensity(d.intensity * (d.flicker ? 1 - d.flicker.depth / 2 : 1)); }
    baked = box.bake(); console.log("hall lights baked", baked, still.length);
    if (!baked) { box.setVisible(false); for (const { l } of still) l.setBaked(false); }
}
function start() {
    bake(); ready = true; play("idle", 0, true);
    zombies.forEach((z, i) => { z.playAnimation(z.findAnimation("Zombie_Idle"), 0, true); z.setAnimationTime(i * .61); });
    if (query.has("act")) perform(query.get("act")); else if (query.has("cast")) perform("cast");
}
// The fire on the shard: steady in his palm, higher as he winds up, a trail as it flies, and out until the next one has grown.
function burn(l) {
    l.shard ??= l.m.findNode("fire"); if (!l.shard) return;
    const now = act ? l.m.getAnimationTime() : 0, at = act === "cast" ? now : 0, flying = at >= 1 && at < 1.34, on = l.shown && !(at >= 1.34 && at < 1.95) && !("burst" in l.seen) && !(act === "combo" && now > .1 && now < 4.05) && !(act === "thrust" && now > .1 && now < 1.72);
    const p = l.shard.getWorldPosition(), d = l.shard.getWorldDirection(0, 1, 0), wound = Math.min(1, Math.max(0, at / .9)) * (at < 1 ? 1 : 0), call = act === "summon" ? Math.min(1, now / 1.35) * Math.max(0, 1 - Math.max(0, after(l, "release", now)) / .4) : 0, hit = after(l, "hit", now), slam = hit >= 0 ? Math.exp(-hit * 4) : 0, burst = after(l, "smash", now) / .35, smash = burst >= 0 ? Math.exp(-burst * .35 * 6) : 0, up = flying ? .5 : .05 + .04 * wound; // in flight it leads by the frame it is behind
    for (const e of [l.blaze, l.core]) {
        if (on !== l.burning) { e.setEmitting(on); e.skipTrail(); }
        e.setPosition(p.x + d.x * up, p.y + d.y * up, p.z + d.z * up);
    }
    l.burning = on; l.blaze.setRate(flying ? 700 : 60 + 90 * wound + 260 * call); l.core.setRate(flying ? 350 : 40 + 50 * wound + 140 * call);
    l.gleam.setRange(6); l.gleam.setPosition(p.x + d.x * .15, p.y + d.y * .15 + (flying ? -.7 : .35), p.z + d.z * .15); // off his hand, which it would burn white; and in flight low, for a pool on the floor
    l.gleam.setIntensity(on ? (flying ? 32 : 4 + 9 * wound * wound + 26 * call * call) * (.85 + .15 * Math.sin(t * 23) * Math.sin(t * 37)) : 0);
    // the staff's light goes where its head goes, flares as it strikes the floor, and dies with him
    l.staff ??= l.m.findNode("staff"); const q = l.staff.getWorldPosition(), w = l.staff.getWorldDirection(0, 1, 0);
    const swelling = after(l, "swell", now), gone = after(l, "burst", now), swell = swelling >= 0 && gone < 0 ? Math.min(1, swelling / 1.6) : 0, blast = gone >= 0 ? Math.exp(-gone * 3.2) : 0;
    const life = act !== "death" ? 1 : "dark" in l.seen ? 0 : gone >= 0 ? .45 + .3 * Math.sin(now * 23) * Math.sin(now * 9) : swelling >= 0 ? .6 + 2.2 * swell : .35 + .45 * Math.max(0, Math.sin(now * 19) * Math.sin(now * 31));
    l.dim += (life - l.dim) * .14;
    if (l.shown && (swell || blast)) dying(l, now, swell, blast, gone);
    if (!l.lit) { l.lit = []; const mesh = l.m.getMesh(); for (let i = 0; i < mesh.getMaterialCount(); i++) { const mat = mesh.getMaterial(i), e = mat.getVec3("emissive"); if (e && e.x + e.y + e.z > 0) l.lit.push([mat, e.x, e.y, e.z]); } console.log("lit materials", l.lit.length); }
    for (const [mat, x, y, z] of l.lit) mat.setVec3("emissive", x * l.dim, y * l.dim, z * l.dim); // his eyes, heart and stones go out too
    const top = { x: q.x + w.x * 1.28, y: q.y + w.y * 1.28, z: q.z + w.z * 1.28 }, from = l.top ?? top; l.top = top;
    if (l.shown && l.swinging) for (let i = 0; i < 14; i++) { const k = (i + Math.random()) / 14, b = 1 - .3 * Math.random() * Math.random(); l.ring.burstAt(1, q.x + (from.x + (top.x - from.x) * k - q.x) * b, q.y + (from.y + (top.y - from.y) * k - q.y) * b, q.z + (from.z + (top.z - from.z) * k - q.z) * b); }
    if (l.shown && burst >= 0 && burst < 1) for (let i = 0; i < 22; i++) { const a = (i + Math.random()) / 22 * 2 * Math.PI, d = .2 + 1.7 * (1 - (1 - burst) * (1 - burst)); l.ring.burstAt(1, top.x + d * Math.cos(a), .1, top.z + d * Math.sin(a)); }
    l.soul.setPosition(q.x + w.x * 1.28, q.y + w.y * 1.28 - 1.9 * Math.min(1, slam * 2), q.z + w.z * 1.28); l.soul.setRange(slam > .02 || smash > .02 ? 7 : 3.6); l.soul.setIntensity(l.shown ? (1.1 + 40 * slam + 16 * smash + 6 * call) * l.dim : 0);
}
// What his clips tell the game as they play, from the markers build_lich.py puts on them (EVENTS there): `seen` has when each came in this move, on the clip's clock.
// hit, smash: the staff strikes the floor. swing, swing.end: its head trails fire. raise, release: he calls the horde. swell, burst, dark: he dies. done: he may go back to what he was doing.
// An effect his clip calls for, by a marker fx.NAME@JOINT: that prefab of effects/lich.scene, where the joint is, or with :floor, below it on the floor. It ends itself.
function spawn(l, e) {
    const [, name, joint, floor] = /^fx\.(\w+)@(\w+)(:floor)?$/.exec(e) ?? [], prefab = name && effects.findPrefab(name), node = joint && l.m.findNode(joint);
    if (!prefab || !node) { console.error("no such effect", e); return; }
    if (!l.shown) return;
    const p = node.getWorldPosition(); prefab.spawnAt(layer, p.x, floor ? l.m.getPosition().y + .12 : p.y, p.z, 0);
}
// Throws an emitter's flames outward in a flat ring, which its own settings can't: its velocity is one way, or a cone. The numbers are in the scene file.
Behavior.register("Ring", class extends Behavior {
    onCreate() {
        const e = this.actor, n = Math.round(this.getParamNumber("count") * (state.q === "low" ? .5 : 1)), far = this.getParamNumber("reach"), near = this.hasParam("reach_min") ? this.getParamNumber("reach_min") : far;
        const lift = this.getParamNumber("lift"), gap = this.getParamNumber("gap"), drag = e.getDrag(), life = e.getLife().y, slows = drag > 0 ? drag / (1 - Math.exp(-drag * life)) : 1 / life, p = e.getWorldPosition();
        for (let i = 0; i < n; i++) {
            const a = (i + Math.random()) / n * 2 * Math.PI, c = Math.cos(a), s = Math.sin(a), h = Math.random(), speed = (near + (far - near) * Math.random()) * slows;
            e.setVelocity(speed * c, lift * h * h, speed * s, 0, .03); e.burstAt(1, p.x + gap * c, p.y, p.z + gap * s);
        }
    }
});
const heard = []; // the last of them, for a look from the console
function hear(l) {
    for (let e; (e = l.m.popAnimationEvent());) {
        if (!act) continue;
        l.seen[e] = l.m.getAnimationTime(); heard.push(`${liches.indexOf(l)} ${act} ${e} ${l.seen[e].toFixed(2)}`); if (heard.length > 100) heard.shift();
        if (e.startsWith("fx.")) { spawn(l, e); continue; }
        if (e === "swing" || e === "swing.end") l.swinging = e === "swing";
        if (l !== liches[0]) continue; // the two play as one, and the hall listens to the first
        if (e === "raise") rise(); else if (e === "burst") fall(); else if (e === "done") { rest(); return; }
    }
}
const after = (l, e, now) => e in l.seen ? now - l.seen[e] : -1; // seconds since, or -1 before it
// The fire that held him together breaks out of him, bursts, and runs over the whole floor.
function dying(l, now, swell, blast, gone) {
    l.chest ??= l.m.findNode("chest"); l.skull ??= l.m.findNode("head"); const c = l.chest.getWorldPosition(), few = state.q === "low" ? .5 : 1, any = (r) => (Math.random() - .5) * 2 * r;
    const at = blast ? l.burst ?? c : c; if (swell) l.burst = { x: c.x, y: c.y, z: c.z };
    for (let i = 0; i < 12 * swell * swell * few; i++) l.ring.burstAt(1, c.x + any(.35), c.y - .15 + any(.55), c.z + any(.35));
    const age = gone / .9;
    if (age >= 0 && age < .16) for (let i = 0; i < 46 * few; i++) { const a = Math.random() * 2 * Math.PI, d = Math.random() * .9; l.ring.burstAt(1, at.x + d * Math.cos(a), .2 + Math.random() * 4.2, at.z + d * Math.sin(a)); }
    if (age >= 0 && age < 1) {
        const out = .4 + 8 * (1 - (1 - age) * (1 - age)), n = Math.round(64 * few * (1 - .4 * age));
        for (let i = 0; i < n; i++) { const a = (i + Math.random()) / n * 2 * Math.PI, d = out - .4 * Math.random(); l.ring.burstAt(1, at.x + d * Math.cos(a), .1, at.z + d * Math.sin(a)); }
    }
    if (blast && !("dark" in l.seen) && Math.random() < .35) { const s = l.skull.getWorldPosition(); l.ring.burstAt(1, s.x + any(.1), s.y + .1, s.z + any(.1)); }
    l.gleam.setPosition(at.x + .5 * fx, at.y + .3, at.z + .5 * fz); l.gleam.setRange(9); l.gleam.setIntensity(30 * swell * swell * (.8 + .2 * Math.sin(now * 41)) + 90 * blast);
}
function fall() { // and the horde goes down with him, the nearest first
    const h = liches[0].m.getPosition();
    zombies.forEach((z, i) => { const p = z.getPosition(); setTimeout(() => { if (act !== "death") return; z.rising = false; z.down = true; z.playAnimation(z.findAnimation(i % 2 ? "Death01" : "Death02"), .1, false); }, 90 * Math.hypot(p.x - h.x, p.z - h.z)); });
}
function perform(name) {
    if (!ready) return;
    if (name !== "death" && name !== "summon") wake();
    const frozen = query.get("at") ?? query.get("cast"); act = name; hold = frozen === null ? null : +frozen;
    for (const l of liches) { while (l.m.popAnimationEvent()); l.seen = {}; l.swinging = false; }
    play(name, frozen !== null ? 0 : name === "hurt" ? .04 : .12, false);
    buttons();
}
const wake = () => { if (zombies.some((z) => z.down)) rise(); };
function move() { if (!ready) return; moving = !moving; if (act === "death") { act = null; for (const l of liches) l.seen = {}; wake(); } if (moving && !act) play("move", .35, true); buttons(); }
function buttons() { document.querySelectorAll("[data-act]").forEach((b) => b.setAttribute("aria-pressed", b.dataset.act === "move" ? moving : b.dataset.act === "death" && act === "death")); }
function rise() { // the dead come up out of the floor, one after another
    zombies.forEach((z, i) => setTimeout(() => { z.playAnimation(z.findAnimation("Zombie_Spawn"), 0, false); z.rising = true; z.down = false; }, i * 320));
}
function rest() { // the move is over
    if (hold !== null) return;
    act = null; for (const l of liches) { l.seen = {}; l.swinging = false; }
    if (moving || way > 0) play("move", .25, true); else play("idle", .15, true);
}
function acting() {
    liches.forEach(hear);
    if (hold !== null && act && liches[0].m.getAnimationTime() >= hold) { for (const { m } of liches) { m.setAnimationTime(hold); m.pauseAnimation(); } hold = Infinity; } // a link with at= plays up to there, since setting the time would pass the events by
}
function frame() {
    const began = performance.now(), dt = Loop.getFrameDeltaTime(); t += dt;
    if (!ready) document.getElementById("top").textContent = `Loading… ${Resource.getPendingCount()} files left`;
    if (!ready && Resource.getPendingCount() === 0 && liches.every(({ m }) => Resource.getStatus(m.getMesh()) === ResourceStatus.READY)) start();
    if (ready) { acting(); glide(dt); }
    for (const z of zombies) if (z.rising && z.getAnimationTime() >= z.getAnimationDuration(z.findAnimation("Zombie_Spawn")) - .001) { z.rising = false; z.playAnimation(z.findAnimation("Zombie_Idle"), .35, true); } // once it has stood up
    if (ready) liches.forEach(burn);
    for (const { l, d } of hall) {
        if (baked && !d.path) continue;
        if (d.path) { const a = 2 * Math.PI * (t / d.path.seconds + d.path.phase); l.setPosition(d.at[0] + d.path.radius * Math.cos(a), d.at[1], d.at[2] + d.path.radius * Math.sin(a)); }
        let s = 1; if (d.flicker) { const k = t * d.flicker.rate + d.flicker.phase; s = 1 - d.flicker.depth / 2 * (1 + Math.sin(2 * Math.PI * k) * Math.sin(2 * Math.PI * (1.7 * k + d.flicker.phase))); }
        l.setIntensity(d.intensity * s);
    }
    for (fed = Math.min(fed + dt, .3); fed >= .03; fed -= .03) { for (const p of torches) fire.burstAt(1, ...p); if (Math.random() < .5) for (const p of candles) wicks.burstAt(1, ...p); }
    // M1's camera: 10 m up and 7 m back, turned 45 degrees. On a tall screen it backs off until both fit.
    const wide = innerWidth / innerHeight, k = state.cam === "play" ? Math.max(1, .62 / wide) : 1;
    if (state.cam === "play") { camera.setPosition(HOME[0] + 7 * RX * k, 10 * k, HOME[2] + 7 * RX * k); camera.lookAt(HOME[0], 0, HOME[2], 0, 1, 0); }
    else { const d = (state.show === "both" ? 4.6 : 3.7) * Math.max(1, 1.15 / wide); camera.setPosition(HOME[0] + d * RX, 2.7, HOME[2] + d * RX); camera.lookAt(HOME[0], 1.65, HOME[2], 0, 1, 0); }
    if ((act === "slam" || act === "combo" || act === "death") && !query.has("at")) { // and the room shakes
        const l = liches[0], now = l.m.getAnimationTime(), s = after(l, act === "slam" ? "hit" : act === "death" ? "burst" : "smash", now), k = s >= 0 ? (act === "slam" ? .13 : act === "death" ? .24 : .07) * Math.exp(-s * (act === "death" ? 4.5 : 8)) : act === "death" ? .02 * Math.max(0, after(l, "swell", now) - .25) : 0;
        if (k > .002) { const c = camera.getPosition(); camera.setPosition(c.x + k * .5 * Math.sin(s * 71), c.y + k * Math.cos(s * 83), c.z - k * .5 * Math.sin(s * 71)); }
    }
    layer.draw();
    spent += performance.now() - began; frames++; since += dt;
    if (since >= .5) {
        document.getElementById("top").textContent = ready ? `${Math.round(frames / since)} fps · ${(spent / frames).toFixed(1)} ms CPU · ${Render.getDrawCalls()} draws · ${Math.round(Render.getTriangleCount() / 1000)}k triangles, shadows included` : document.getElementById("top").textContent;
        frames = 0; since = 0; spent = 0;
    }
}
document.querySelectorAll("[data-k] button").forEach((b) => b.onclick = () => {
    const k = b.parentElement.dataset.k; state[k] = b.dataset.v; query.set(k, b.dataset.v);
    if (k === "q") location.search = query; else { history.replaceState(null, "", "?" + query); place(); }
});
document.querySelectorAll("[data-act]").forEach((b) => b.onclick = () => b.dataset.act === "move" ? move() : perform(b.dataset.act));
globalThis.lich = { heard, act: () => act, ready: () => ready, waiting: () => Render.getWaitingCount(), stats: () => [Render.getDrawCalls(), Render.getTriangleCount()] };
Window.setTitle("Lich in the Keep");
if (level.msaa) Window.setFlags(WindowFlag.MSAA);
App.enableGltf(); App.enableShadows(); App.enableEmitters();
App.run(init, null, frame, null);
