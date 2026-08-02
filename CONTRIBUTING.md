# Contributing to Error Handler Plugin

This guide is for consultants and engineers extending or maintaining this plugin. It explains how to add client-specific behavior without modifying core IP assets.

---

## Core IP boundary

The following files are **core IP** — they define the standard interface and must not be modified for client-specific work:

| File | Why it is protected |
|---|---|
| `src/main/mule/error-handler-rabbitMQ.xml` | Defines the canonical RabbitMQ flow contract |
| `src/main/mule/error-handler-kafka.xml` | Defines the canonical Kafka flow contract |
| `src/main/resources/application-types.xml` | Studio-generated; regenerated on structural changes |
| `pom.xml` | Build configuration; version and dependency changes require review |

Changes to these files must go through a review cycle and result in a version bump (see Versioning below).

---

## Extension pattern — client-specific overlay

Client customizations belong in the **consuming application**, not in this plugin. The plugin exposes named entry flows that applications call by reference:

- `handleError-rabbitMQ`
- `handleError-apacheKafka`

**Do not fork this repository for each client.** Instead:

1. Deploy the core plugin to the client's Anypoint Exchange org (one-time, versioned).
2. In the client application, `<import>` the relevant plugin flow file.
3. Add client-specific error transformation logic in the application's own error handler, before the `<flow-ref>` to the plugin.

```xml
<!-- Client application — error handler scope -->
<on-error-propagate>
    <!-- Client-specific: enrich with their correlation ID system -->
    <set-variable variableName="correlationId" value="#[attributes.headers['X-Correlation-ID'] default uuid()]"/>

    <ee:transform>
        <ee:variables>
            <ee:set-variable variableName="error"><![CDATA[
%dw 2.0
output application/java
---
{
    errorObj         : error,
    customErrorMsg   : "Order processing failed for order " ++ vars.orderId,
    errorReplay      : false,
    errorEmail       : { sub: null, to: "ops@client.com", cc: null, body: null },
    errorIssueTicket : false,
    appDetails       : { appName: app.name, flowName: flow.name, env: vars.env default "DEV" }
}
            ]]></ee:set-variable>
        </ee:variables>
    </ee:transform>

    <flow-ref name="handleError-rabbitMQ"/>
</on-error-propagate>
```

---

## Extending the email template

The `emailTemplate.html` is not part of the core IP contract — it is a presentation asset. To customize it for a client:

1. Copy `src/main/resources/emailTemplate.html` into the client's **application** resource directory.
2. Modify the copy (logo, branding colors via `styles.css`, footer text).
3. Update the `<parse-template>` location in `rabbitMQ-error-email-consumer` to point to the new file — or override the consumer flow in the client application.

Do not replace the Mule DataWeave expressions inside the template; they are required for dynamic content injection.

---

## Implementing stub consumers (replay & ticketing)

v1.0.0 ships with stub consumers for replay and ticketing. To implement them for a client:

**Option A — Implement within this plugin (affects all clients on this version):**
- Bump the minor version (`1.1.0`).
- Implement the consumer flow bodies in `error-handler-rabbitMQ.xml` / `error-handler-kafka.xml`.
- Re-publish to Exchange.

**Option B — Implement in the client application (client-only, recommended):**
- The stub consumer flows listen on `queue_errors_replay` / `queue_errors_issue_ticket`.
- In the client application, create a separate Mule application that also listens on those queues and performs the replay/ticketing action.
- This avoids modifying the plugin and isolates the client's implementation.

---

## Adding a new messaging backend

To add a third messaging backend (e.g., Azure Service Bus, Amazon SQS):

1. Create a new file `src/main/mule/error-handler-<transport>.xml`.
2. Mirror the structure of the existing RabbitMQ or Kafka file:
   - Connection config
   - `publishMessage-<transport>` flow
   - `handleError-<transport>` entry flow (normalizes payload, sets `routingKey`, calls `publishMessage`)
   - `<transport>-consumer-orchestrationFlow` (listens on `queue_errors`, Scatter-Gather)
   - Sub-flows: `errorReplay-<transport>`, `errorEmail-<transport>`, `errorTicket-<transport>`
   - Consumer flows for each queue
3. Add the new connector dependency to `pom.xml`.
4. Add the new `<transport>.*` properties to `templates/config.properties.template`.
5. Document the new backend in `docs/architecture.md`.
6. Bump the minor version.

---

## Pull request checklist

Before submitting a change to core files:

- [ ] The `vars.error` payload schema is unchanged (or documented as a breaking change with a major version bump)
- [ ] No credentials, org IDs, personal emails, or internal hostnames are introduced
- [ ] `templates/config.properties.template` is updated if new properties are added
- [ ] `docs/architecture.md` is updated if flow structure changes
- [ ] `CLAUDE.md` constraints table is updated if new no-touch files are added
- [ ] Version in `pom.xml` is bumped appropriately
- [ ] The `scripts/deploy.sh` script still works with the updated `pom.xml`

---

## Versioning

| Change type | Version bump | Example |
|---|---|---|
| Bug fix, no contract change | Patch | `1.0.0` → `1.0.1` |
| New feature, backward compatible | Minor | `1.0.0` → `1.1.0` |
| Breaking change to `vars.error` | Major | `1.0.0` → `2.0.0` |

After bumping the version, update it in:
- `pom.xml` `<version>` tag
- README.md dependency snippet and release notes
