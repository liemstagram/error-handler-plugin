# Architecture Overview — Error Handler Plugin

## Purpose

The Error Handler Plugin is a reusable MuleSoft 4.x mule-plugin that centralizes error handling across an organization's integration estate. It decouples error detection from error processing, enabling operational teams to configure handling behavior (notifications, replay, ticketing) without modifying individual application flows.

## High-Level Architecture

```
  [Any MuleSoft Application]
          │
          │  vars.error = { errorObj, errorEmail, errorReplay, ... }
          │
          ▼
  ┌───────────────────┐
  │  handleError-*    │  (entry point flow — RabbitMQ or Kafka variant)
  │  (Plugin Flow)    │
  └────────┬──────────┘
           │  Publishes normalized error payload to:
           ▼
  ┌─────────────────────┐
  │  queue_errors        │  (main error topic / exchange routing key)
  └────────┬────────────┘
           │
           ▼
  ┌────────────────────────────────┐
  │  *-consumer-orchestrationFlow  │  (Scatter-Gather to all handlers)
  └───┬──────────┬──────────┬──────┘
      │          │          │
      ▼          ▼          ▼
  [Replay]   [Email]   [Ticket]
  sub-flow   sub-flow  sub-flow
      │          │          │
      ▼          ▼          ▼
  queue_     queue_     queue_
  errors_    errors_    errors_
  replay     email      issue_ticket
      │          │          │
      ▼          ▼          ▼
  [replay    [email     [ticket
  consumer]  consumer]  consumer]
  (stub)     (sends     (stub)
              SMTP)
```

## Messaging Backends

Two parallel implementations are provided. Only one should be imported per application deployment.

| Implementation | File | Entry Flow | Config Key |
|---|---|---|---|
| RabbitMQ (AMQP) | `error-handler-rabbitMQ.xml` | `handleError-rabbitMQ` | `rabbitMQ.*` |
| Apache Kafka | `error-handler-kafka.xml` | `handleError-apacheKafka` | `kafka.*` |

### Queue / Topic Topology

| Name | Purpose |
|---|---|
| `queue_errors` | Inbound — all raw error events land here |
| `queue_errors_email` | Routed here when `errorEmail` is populated |
| `queue_errors_replay` | Routed here when `errorReplay: true` (stub — logs only) |
| `queue_errors_issue_ticket` | Routed here when `errorIssueTicket: true` (stub — logs only) |

## Error Payload Contract

The calling application sets `vars.error` before invoking the plugin entry flow:

```dataweave
%dw 2.0
output application/java
---
{
    errorObj         : error,          // Mandatory — MuleSoft Error object
    customErrorMsg   : null,           // Optional — override the default error description
    errorReplay      : false,          // Optional — boolean; triggers replay queue routing
    errorEmail       : {               // Optional — null to suppress email
        sub  : null,                   // Email subject (defaults to "[env]: [appName] - Exception Occurred")
        to   : "ops@example.com",      // Mandatory if errorEmail is set
        cc   : null,                   // Optional (defaults to 'to')
        body : null                    // Optional (defaults to "Please contact Support Team")
    },
    errorIssueTicket : false,          // Optional — boolean; triggers ticket queue routing
    appDetails       : {               // Mandatory
        appName  : app.name,
        flowName : flow.name,
        env      : vars.env default "DEV"
    }
}
```

## Normalized Message Schema (on queue)

```json
{
  "errorType"       : "MULE:CONNECTIVITY",
  "errorCode"       : 500,
  "errorMessage"    : "Connection refused to downstream API",
  "errorReplay"     : false,
  "errorEmail"      : { "sub": null, "to": "ops@example.com", "cc": null, "body": null },
  "errorIssueTicket": false,
  "appDetails"      : { "appName": "order-api", "flowName": "post-order", "env": "PROD" }
}
```

## Security Model

- All credentials (`rabbitMQ.pwd`, `email.pwd`) must be **Secure Properties** — encrypted at rest using Anypoint Secure Properties Tool.
- Property files (`config-<env>.properties`) are excluded from packaging by `pom.xml` and from version control by `.gitignore`.
- The Anypoint Organization UUID must be supplied at build time via `ANYPOINT_ORG_ID` environment variable — it is not stored in source.

## Extension Points

| Capability | Where to extend |
|---|---|
| Custom email body/template | Replace or extend `emailTemplate.html` |
| Replay logic | Implement `rabbitMQ-error-replay-consumer` / `kafka-error-replay-consumer` flow bodies |
| Ticketing integration | Implement `rabbitMQ-error-ticket-consumer` / `kafka-error-ticket-consumer` flow bodies |
| Additional routing | Add routes to the Scatter-Gather in `*-consumer-orchestrationFlow` |

See `CONTRIBUTING.md` for the client extension pattern.
