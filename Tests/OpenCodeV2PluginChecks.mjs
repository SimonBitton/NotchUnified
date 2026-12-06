import { readFile, writeFile, chmod, mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import assert from "node:assert/strict";

const directory = await mkdtemp(join(tmpdir(), "notch-plugin-v2-"));
const oldHome = process.env.HOME;
try {
  const helper = join(directory, "helper"), record = join(directory, "events.jsonl");
  process.env.HOME = directory;
  process.env.NOTCH_PLUGIN_TEST_RECORD = record;
  await writeFile(helper, '#!/usr/bin/python3\nimport sys,json,os\nwith open(os.environ["NOTCH_PLUGIN_TEST_RECORD"],"a") as f: f.write(json.dumps({"args":sys.argv[1:],"data":json.load(sys.stdin)})+"\\n")\n');
  await chmod(helper, 0o700);
  let changed = false;
  const source = (await readFile(process.argv[2], "utf8")).replace(/spawn\(("(?:[^"\\]|\\.)*"),/, (_, literal) => {
    assert.equal(JSON.parse(literal), "/usr/bin/true"); changed = true;
    return `spawn(${JSON.stringify(helper)},`;
  });
  assert.ok(changed);
  const path = join(directory, "plugin.mjs"); await writeFile(path, source);
  const { default: plugin } = await import(pathToFileURL(path).href);
  assert.equal(plugin.id, "notch-unified"); assert.equal(typeof plugin.setup, "function");
  let subscription;
  const queue = [], wake = [];
  const stream = { async *[Symbol.asyncIterator]() {
    while (!subscription.signal.aborted) {
      if (!queue.length) await new Promise(resolve => wake.push(resolve));
      if (queue.length) yield queue.shift();
    }
  } };
  const cleanup = await plugin.setup({ app: { version: "2.4.1" }, location: { directory: "/tmp/Fallback" }, event: { subscribe(options) { subscription = options; return stream; } } });
  const healthFile = join(directory, "Library/Application Support/NotchUnified/AgentConnectors/opencode.json");
  assert.equal(JSON.parse(await readFile(healthFile, "utf8")).phase, "ready");
  assert.ok(subscription.types.includes("form.created"));
  const rows = async () => (await readFile(record, "utf8").catch(() => "")).trim().split("\n").filter(Boolean).map(JSON.parse);
  const cases = [
    ["session.execution.started", { sessionID: "s1" }, "working"],
    ["permission.asked", { sessionID: "s1", message: "private prompt" }, "waiting"],
    ["form.created", { form: { sessionID: "s1", fields: ["private question"] } }, "waiting"],
    ["form.replied", { sessionID: "s1", answer: "private answer" }, "working"],
    ["session.execution.succeeded", { sessionID: "s1" }, "completed"]
  ];
  for (const [index, [type, data, state]] of cases.entries()) {
    queue.push({ type, data, location: { directory: "/tmp/Actual project" } }); wake.shift()?.();
    for (let attempt=0; attempt<50 && (await rows()).length<=index; attempt++) await new Promise(resolve=>setTimeout(resolve,30));
    const events = await rows();
    assert.deepEqual(events[index], { args: ["opencode", state], data: { session_id: "s1", cwd: "/tmp/Actual project" } });
  }
  await cleanup(); wake.shift()?.();
  assert.ok(subscription.signal.aborted);
  assert.equal(JSON.parse(await readFile(healthFile, "utf8")).phase, "stopped");
  console.log("PASS: OpenCode 2 default definition, real event envelopes, form/permission projection, privacy and stream cleanup");
} finally {
  if (oldHome === undefined) delete process.env.HOME; else process.env.HOME = oldHome;
  await rm(directory, { recursive: true, force: true });
}
