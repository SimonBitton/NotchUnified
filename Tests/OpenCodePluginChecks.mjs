import { readFile, writeFile, chmod, mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import assert from "node:assert/strict";

const directory = await mkdtemp(join(tmpdir(), "notch-plugin-check-"));
try {
  const plugin = process.argv[2];
  const helper = join(directory, "helper");
  const record = join(directory, "events.jsonl");
  process.env.NOTCH_PLUGIN_TEST_RECORD = record;
  await writeFile(helper, '#!/usr/bin/python3\nimport sys,json,os\nwith open(os.environ["NOTCH_PLUGIN_TEST_RECORD"],"a") as f: f.write(json.dumps({"args":sys.argv[1:],"data":json.load(sys.stdin)})+"\\n")\n');
  await chmod(helper, 0o700);
  const source = await readFile(plugin, "utf8");
  // Replace only the executable literal used by the generated plugin.
  const testPlugin = join(directory, "plugin.mjs");
  let replaced = false;
  const projected = source.replace(/spawn\(("(?:[^"\\]|\\.)*"),/, (_, literal) => {
    assert.equal(JSON.parse(literal), "/usr/bin/true"); replaced = true;
    return `spawn(${JSON.stringify(helper)},`;
  });
  assert.ok(replaced);
  await writeFile(testPlugin, projected);
  const { NotchUnified } = await import(pathToFileURL(testPlugin).href);
  const hooks = await NotchUnified({ directory: "/tmp/Test project" });
  const rows = async () => (await readFile(record, "utf8").catch(() => "")).trim().split("\n").filter(Boolean).map(JSON.parse);
  for (const [index, type, expected] of [[1,"session.status","working"],[2,"permission.asked","waiting"],[3,"question.replied","working"],[4,"session.idle","completed"]]) {
    await hooks.event({ event: { type, properties: { sessionID: "test-session", status: { type: "busy" }, prompt: "private prompt", answers: "private answers" } } });
    for (let attempt = 0; attempt < 50 && (await rows()).length < index; attempt++) await new Promise(resolve => setTimeout(resolve, 30));
    const events = await rows();
    assert.equal(events.length, index);
    assert.deepEqual(events[index - 1], { args: ["opencode", expected], data: { session_id: "test-session", cwd: "/tmp/Test project" } });
  }
  await hooks.event({ event: { type: "message.updated", properties: { sessionID: "test-session" } } });
  await new Promise(resolve => setTimeout(resolve, 100));
  assert.equal((await rows()).length, 4);
  console.log("PASS: actual generated OpenCode hook spawns bridge with literal arguments and excludes prompt/answer data");
} finally { await rm(directory, { recursive: true, force: true }); }
