# Helm chart — FasterFixes on Kubernetes

Installs a single FasterFixes deployment (web + widget API + MCP server +
background worker, one Next.js process) on a Kubernetes cluster. Written for
the **HomeLab** cluster — see
[ADR-007](https://github.com/timoa-ai/timoa.k8s/blob/main/homelab/docs/adr/007-faster-fixes-self-hosted.md)
in `timoa-ai/timoa.k8s` for why the chart lives here, in the fork, instead of
in that GitOps repository.

## What the chart does not do

| Out of chart     | Why                                                                             |
| ----------------- | -------------------------------------------------------------------------------- |
| PostgreSQL         | External, shared instance — `database.host` names it                            |
| R2 / object storage | External; credentials come from the runtime Secret, not this chart             |
| Inngest server     | External, self-hosted separately — `INNGEST_BASE_URL` is a runtime Secret key  |
| The runtime Secret | OpenTofu owns it; the chart only references it by name (`runtimeSecret.name`)  |
| The namespace      | OpenTofu creates it, so the Secret exists before the first sync (`CreateNamespace=false`) |
| Ingress            | The public path is a Cloudflare tunnel pointed at the Service by name, not a Kubernetes Ingress. A LAN Ingress, if ever wanted, is a raw manifest alongside the Application, not a chart template. |

## Image pin: digest, not tag

`image.digest` **must** be a `sha256:<hex>` value published by the fork's
image-build workflow, and the chart pulls by it, not by `image.tag`
(`faster-fixes.image` in `_helpers.tpl`). The workflow has observed the
same commit produce two different digests on separate runs (layer
timestamps), so the tag alone cannot be trusted to name one image.
`image.tag` is kept only as a human-readable record (a pod annotation) —
changing it alone does nothing.

The chart refuses to render without a well-formed digest: a silent
`ImagePullBackOff` on an unpinned image is a worse failure than a template
error at install time.

## The runtime Secret

`runtimeSecret.enabled: true` plus `runtimeSecret.name: <secret>` mounts the
whole Secret with `envFrom`. The chart never templates an individual
variable from it — every key (`DATABASE_URL`, `BETTER_AUTH_SECRET`,
`R2_*`, `INNGEST_*`, `SMTP_*`, ...) is one more place to keep in step if it
were duplicated here. See `homelab/tofu-apps/app-faster-fixes.tf` in
`timoa-ai/timoa.k8s` for the Secret's contents.

`NEXT_PUBLIC_*`, `BASE_URL` and `STORAGE_BUCKET_NAME` are baked into the
image at build time. They are also present in the runtime Secret so both
sides agree, but **changing them there alone does nothing to the browser
bundle** — that needs a rebuild of the image.

## No health route

There is no `/api/health` in the app's route tree, so every probe
(`startupProbe`, `readinessProbe`, `livenessProbe`) is a bare TCP socket
check on the Next.js port (named `http`, defaulting to `3000`). Do not
switch these to an `httpGet` probe against a guessed path — a 404 fails the
probe and keeps the pod out of the Service.

## Waiting for the database

The entrypoint runs `prisma migrate deploy` before `next start`. Without an
init step the pod crash-loops on every restart until the database exists;
`waitForDependencies.enabled: true` (the default) adds an initContainer that
blocks on a TCP connection to `database.host:database.port` first.
`database.host` is required when this is enabled — the chart refuses to
render otherwise.

That initContainer sets `securityContext` to the same values as the app
container. `allowPrivilegeEscalation: false` and `capabilities.drop: [ALL]`
have to be set on every container when the namespace enforces Pod Security
`restricted`; the pod-level `seccompProfile` and `runAsNonRoot` do not cover
them.

## NetworkPolicy — disabled by default

The app serves the open internet (a client's browser embeds the widget), so
`networkPolicy.enabled: false` by default: a default-deny policy nobody has
tested is how the app silently stops receiving feedback. If you do enable
it:

- `networkPolicy.ingressFrom` defaults to "anywhere in the cluster" —
  tighten it to the cloudflared connector pod's labels once confirmed, or
  the tunnel route itself stops working.
- `networkPolicy.inngest.enabled: true` opens egress to the Inngest
  namespace on its port; it is off by default so enabling the policy does
  not silently also need a second change.
- `networkPolicy.allowExternalEgress` (default `true`) opens egress to the
  internet on `networkPolicy.externalEgressPorts` (443 for R2, 587 for the
  SMTP relay) — disable it and add specific rules instead if that is too
  broad for your environment.

## Installing

The chart alone has no runnable defaults — `image.digest`,
`runtimeSecret.name` and `database.host` are all empty or disabled. See
`homelab/apps/faster-fixes/values.yaml` in `timoa-ai/timoa.k8s` for the
values the HomeLab ArgoCD Application renders this chart with.

```sh
helm template faster-fixes . \
  --set image.tag=<fork-sha> \
  --set image.digest=sha256:<64 hex> \
  --set runtimeSecret.enabled=true \
  --set runtimeSecret.name=faster-fixes \
  --set database.host=postgres.db.svc.cluster.local
```
