# Telemetry

Every project exports OpenTelemetry logs and traces to Grafana Cloud over OTLP/HTTP. Servers send them to the Grafana Cloud OTLP gateway directly; native clients send them to the telemetry relay, so no app binary holds a Grafana token. Metrics are not exported.

## Resource attributes

| Attribute | Value |
| --- | --- |
| `service.namespace` | The repo name, e.g. `nest`, `personal-shopper` |
| `service.name` | The component, e.g. `web`, `mcp-server`, `edge-functions`, `server`, `ios`, `macos`, `ios-widget` |
| `deployment.environment` | `production`, `preview` or `development`; from `VERCEL_ENV` on Vercel, the build configuration in Swift (`DEBUG` → `development`) |
| `deployment.environment.name` | The same value as `deployment.environment`, under its current semantic-convention name (Grafana Application Observability reads it); servers set both |
| `service.version` | The git SHA where available (`VERCEL_GIT_COMMIT_SHA`, a build arg); `CFBundleShortVersionString (CFBundleVersion)` in apps |
| `cloud.platform` | `aws_lambda` on Vercel (`VERCEL` set), the platform Vercel Functions run on; Grafana Application Observability recognises it as serverless, and has no Vercel value |
| `host.id` | The machine ID on a long-lived host, e.g. `FLY_MACHINE_ID` on Fly.io |

Servers set `cloud.platform` or `host.id` so Application Observability can identify their host; without either its host-attributes quality check fails. Never set either off the platform (local development, CI).

Outgoing calls are client spans carrying `peer.service` (the remote host, or a logical name such as `supabase`): Grafana's service graph generator names a dependency that sends no spans of its own by `peer.service` or `net.peer.name`, and ignores `server.address`, so without it the call is missing from the service map and Application Observability's service-graph-metrics quality check fails. Name them `<METHOD> <host>` (or `<METHOD> <route template>`), never the full URL: span metrics key each series by span name, so a path or query string holding dates or IDs makes a series per value. `@vercel/otel`'s fetch instrumentation names spans `fetch <METHOD> <url>` unless the call sets `opentelemetry: { spanName, attributes }` in its `RequestInit`, so set both there (`attributes` carrying `peer.service` and `server.address`).

Log records carry the current trace and span IDs and a mapped severity. Never log secrets, tokens, cookies, auth headers or personal data.

## Servers

Configured by the standard OTLP variables; with `OTEL_EXPORTER_OTLP_ENDPOINT` unset (local development, CI, previews until provisioned), exporters are silent no-ops.

| Variable | Value |
| --- | --- |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | `https://otlp-gateway-prod-<region>.grafana.net/otlp`; the SDK appends `/v1/logs` and `/v1/traces` |
| `OTEL_EXPORTER_OTLP_HEADERS` | `Authorization=Basic <base64 of instanceId:token>`, the token being a Grafana Cloud Access Policy token scoped `logs:write`, `traces:write`, `metrics:write` |
| `OTEL_EXPORTER_OTLP_PROTOCOL` | `http/protobuf` |

They live in the Shared 1Password Environment for local development ([1Password Environments](1password-environments.md)) and, for deployments, wherever the project keeps its runtime secrets:

| Host | Where |
| --- | --- |
| Vercel | Project environment variables (Production, and Preview to export previews) |
| Fly.io | `fly secrets set` |
| Supabase Edge Functions | `supabase secrets set` |
| Droplet | The service's `.env` |

Export with batch processors:

- Serverless: flush after the response is sent, with `after()` in Next.js, `waitUntil` from `@vercel/functions` in plain Vercel functions and `EdgeRuntime.waitUntil` in Supabase Edge Functions.
- Long-lived processes: flush on `SIGTERM`.

### Request logs

Every server emits exactly one log record per handled request, inside the request's server span so it carries its trace and span IDs:

| Field | Value |
| --- | --- |
| Body | `request completed` |
| Severity | `INFO`; `WARN` for a 4xx status; `ERROR` for a 5xx status or a thrown error |
| `http.request.method` | The method |
| `http.route` | The route template (e.g. `/projects/[slug]`), never the raw path |
| `http.response.status_code` | The status |
| `duration_ms` | The handling time in whole milliseconds |

Never the query string, headers, cookies, tokens, bodies or user identifiers. Emit it from one central place: a Fastify `onResponse` hook, the handler wrapper of a plain Vercel or Edge function, or, in Next.js, a span processor that reads Next.js's root request span (`BaseServer.handleRequest`, which holds the method, route and status) and flushes the log processors whenever `@vercel/otel` flushes spans after a response. `BatchLogRecordProcessor` returns at once from a `forceFlush` called while another is in flight, so wrap it in a processor that queues each flush behind the previous one; otherwise a record emitted during another flush (e.g. `log()`'s `after()` flush) misses the response's flush and is lost when the function freezes. Requests Next.js middleware answers itself (e.g. redirects) have no root request span and are not logged. Query them with `{service_namespace="<repo>"} |= "request completed"`.

Node projects pin the same Node major as everything else (Node 26).

## Native clients

iOS, macOS, Windows and browser clients send OTLP/HTTP (protobuf or JSON) to the relay, without auth headers:

- `https://telemetry.willsawyerrrr.dev/v1/logs`
- `https://telemetry.willsawyerrrr.dev/v1/traces`

The relay holds the Grafana token, accepts only allow-listed `service.namespace` values (one per repo), caps body size and rate-limits. Adding a client to a new repo means allow-listing its namespace in `telemetry-relay`.

Swift apps copy [`templates/swift`](../templates/swift/README.md), which reads the relay URL from the `TelemetryEndpoint` Info.plist key (an empty string disables export), buffers app extensions' records for the host app to upload, and reports MetricKit crashes, hangs, CPU and disk-write exceptions and slow launches as log records (`event.name` `app.crash`, `app.hang`, …, with `exception.*` attributes and an unsymbolicated `exception.stacktrace`; see the template README to symbolicate). Errors it logs or records on spans are exported as their type and code only (`CKError` partial failures as counts by code), never their text or `userInfo`, unless the error type conforms to `SafelyDescribedError`; errors bridged to `NSError` are typed by their domain (`CKErrorDomain` → `CKError`), and failed spans set a low-cardinality `error.type` (e.g. `CKError.partialFailure`). Apps adopt changes to the template by copying its files again.

## Viewing

Grafana Cloud → Explore: logs in Loki, traces in Tempo. Resource attributes become labels, e.g. `{service_namespace="nest", service_name="ios", deployment_environment="production"}`. A log line's trace ID links to its trace. Crash reports: `{service_namespace="nest"} | event_name="app.crash"`. Each service's dashboard and alerts, and each app's overview dashboard, come from [Grafana Terraform](terraform.md).
