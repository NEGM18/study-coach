// HTTP client for the Python worker (services/worker/server.py), where Models A, B and C run.
// Kept apart from index.ts so it can be tested without Supabase: `deno test supabase/functions/api`.

export type Json = Record<string, unknown>;
export type WorkerHealth = { ok: boolean; at: number; status?: string; models?: Json; reason?: string };
export type WorkerAnswer = { status: number; body: Json };

export class WorkerClient {
  last: WorkerHealth | null = null;

  constructor(
    readonly url: string,
    private readonly secret: string,
    private readonly healthMs = 4_000,
    private readonly cacheMs = 30_000,
  ) {
    this.url = url.trim().replace(/\/+$/, "");
  }

  configured(): boolean {
    return Boolean(this.url && this.secret);
  }

  /** GET /health, cached for `cacheMs` unless `fresh`. */
  async health(fresh = false): Promise<WorkerHealth> {
    if (!this.configured()) return { ok: false, at: Date.now(), reason: "not configured" };
    if (!fresh && this.last && Date.now() - this.last.at < this.cacheMs) return this.last;
    try {
      const res = await fetch(`${this.url}/health`, { signal: AbortSignal.timeout(this.healthMs) });
      const body = await res.json().catch(() => ({})) as Json;
      this.last = res.ok
        ? { ok: true, at: Date.now(), status: body.status as string, models: body.models as Json }
        : { ok: false, at: Date.now(), reason: `HTTP ${res.status}` };
      if (body.status === "degraded") console.warn("worker is running with some models stepped down", body.models);
    } catch (error) {
      this.last = { ok: false, at: Date.now(), reason: String(error).slice(0, 120) };
    }
    return this.last;
  }

  /** POST /jobs/{id}/run. null when the worker could not be reached, refused the secret, or is down (502+). */
  async run(jobId: number, timeoutMs: number): Promise<WorkerAnswer | null> {
    try {
      const res = await fetch(`${this.url}/jobs/${jobId}/run`, {
        method: "POST",
        headers: { Authorization: `Bearer ${this.secret}` },
        signal: AbortSignal.timeout(timeoutMs),
      });
      const body = await res.json().catch(() => ({})) as Json;
      if (res.status === 401) {
        console.error("the worker refused WORKER_SECRET; set the same secret on the worker and the Edge Function");
        this.last = { ok: false, at: Date.now(), reason: "secret refused" };
        return null;
      }
      if (res.status >= 502) {
        this.last = { ok: false, at: Date.now(), reason: `HTTP ${res.status}` };
        return null;
      }
      return { status: res.status, body };
    } catch (error) {
      console.error(`worker call for job ${jobId} failed`, error);
      this.last = { ok: false, at: Date.now(), reason: String(error).slice(0, 120) };
      return null;
    }
  }
}
