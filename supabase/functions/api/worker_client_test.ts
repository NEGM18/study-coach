// deno test supabase/functions/api/worker_client_test.ts --allow-net
import { assert, assertEquals } from "jsr:@std/assert@1";
import { WorkerClient } from "./worker_client.ts";

type Reply = { status: number; body: unknown };
type Seen = { method: string; path: string; auth: string | null };

function fakeWorker(answer: (req: Request) => Reply) {
  const seen: Seen[] = [];
  const server = Deno.serve({ port: 0, hostname: "127.0.0.1", onListen() {} }, (req) => {
    seen.push({ method: req.method, path: new URL(req.url).pathname, auth: req.headers.get("Authorization") });
    const { status, body } = answer(req);
    return Response.json(body, { status });
  });
  const url = `http://127.0.0.1:${(server.addr as Deno.NetAddr).port}/`;
  return { url, seen, close: () => server.shutdown() };
}

Deno.test("not configured without both the URL and the secret", async () => {
  assertEquals(new WorkerClient("", "s").configured(), false);
  assertEquals(new WorkerClient("http://w", "").configured(), false);
  assertEquals((await new WorkerClient("", "").health()).ok, false);
});

Deno.test("health reports the worker's models and is cached", async () => {
  const worker = fakeWorker(() => ({ status: 200, body: { status: "ok", models: { knowledge: { active: "v2" } } } }));
  const client = new WorkerClient(worker.url, "s3cret");
  const first = await client.health();
  assert(first.ok);
  assertEquals((first.models?.knowledge as { active: string }).active, "v2");
  await client.health();
  assertEquals(worker.seen.length, 1);
  await client.health(true);
  assertEquals(worker.seen.length, 2);
  await worker.close();
});

Deno.test("run sends the secret and returns the worker's answer", async () => {
  const worker = fakeWorker((req) => ({
    status: req.headers.get("Authorization") === "Bearer s3cret" ? 200 : 401,
    body: { status: "done", path: "worker", models: { knowledge: "v1" } },
  }));
  const client = new WorkerClient(worker.url, "s3cret");
  const answer = await client.run(42, 2_000);
  assertEquals(answer?.status, 200);
  assertEquals(answer?.body.path, "worker");
  assertEquals(worker.seen[0], { method: "POST", path: "/jobs/42/run", auth: "Bearer s3cret" });
  await worker.close();
});

Deno.test("a refused secret or a down worker means fall back", async () => {
  const refusing = fakeWorker(() => ({ status: 401, body: { detail: "Worker secret required" } }));
  const client = new WorkerClient(refusing.url, "wrong");
  assertEquals(await client.run(1, 2_000), null);
  assertEquals(client.last?.reason, "secret refused");
  await refusing.close();

  const down = fakeWorker(() => ({ status: 503, body: {} }));
  assertEquals(await new WorkerClient(down.url, "s").run(1, 2_000), null);
  await down.close();

  const gone = new WorkerClient("http://127.0.0.1:9", "s", 500);
  assertEquals((await gone.health(true)).ok, false);
  assertEquals(await gone.run(1, 500), null);
});

Deno.test("409 (someone already has the job) is an answer, not a failure", async () => {
  const worker = fakeWorker(() => ({ status: 409, body: { status: "running" } }));
  const answer = await new WorkerClient(worker.url, "s").run(7, 2_000);
  assertEquals(answer?.status, 409);
  await worker.close();
});
