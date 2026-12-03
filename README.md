# Error Handler Plugin

> A production-grade, reusable MuleSoft 4.x plugin that centralizes error handling across an integration estate — decoupling detection from processing and eliminating boilerplate across every application.

---

## Executive Summary

Enterprise MuleSoft programs routinely duplicate error-handling logic across dozens of APIs and integrations. The **Error Handler Plugin** solves this by providing a single, importable mule-plugin that any application can delegate errors to. Once deployed to Anypoint Exchange, a developer adds two lines of configuration and a flow reference — and gains email notification, error replay routing, and issue ticketing stubs out of the box.

**Business value:**
- Reduces per-application error handling effort from days to minutes.
- Standardizes operational visibility across all integration errors.
- Makes error handling behavior configurable by operations, not developers.
- Supports both RabbitMQ (AMQP) and Apache Kafka messaging backends.

---

## Architecture Overview

See [`docs/architecture.md`](docs/architecture.md) for the full flow diagram, queue topology, payload contract, and security model.

**In brief:** the application captures an error, sets a structured `vars.error` variable, and calls the plugin entry flow. The plugin normalizes and publishes the error to a messaging queue. An orchestration consumer fans out to email, replay, and ticketing sub-flows based on the payload flags.

---

## Quickstart Guide

### Prerequisites

- Anypoint Studio 7.x or Mule Maven Plugin 3.x
- Access to Anypoint Exchange in your organization
- A running RabbitMQ or Apache Kafka instance
- An SMTP server for email notifications

### Step 1 — Add the dependency to your application `pom.xml`

Replace `YOUR_ORG_ID` with your Anypoint Organization UUID:

```xml
<dependency>
    <groupId>YOUR_ORG_ID</groupId>
    <artifactId>error-handler-plugin</artifactId>
    <version>1.0.0</version>
    <classifier>mule-plugin</classifier>
</dependency>
```

### Step 2 — Import the plugin flow

Add an `<import>` element in your application's global configuration file. Choose the variant that matches your messaging infrastructure:

```xml
<!-- RabbitMQ variant -->
<import doc:name="Import" file="error-handler-rabbitMQ.xml" />

<!-- OR Apache Kafka variant -->
<import doc:name="Import" file="error-handler-kafka.xml" />
```

### Step 3 — Configure connection properties

Copy [`templates/config.properties.template`](templates/config.properties.template) to `src/main/resources/config-dev.properties` and populate the values. Secure properties (`rabbitMQ.pwd`, `email.pwd`) must be encrypted using the Anypoint Secure Properties Tool before committing to your deployment pipeline.

```properties
# Kafka
kafka.bootstrap.server=kafka.internal.example.com:9092

# RabbitMQ
rabbitMQ.host=rabbitmq.internal.example.com
rabbitMQ.port=5672
rabbitMQ.vHost=my-vhost
rabbitMQ.uname=my-user
rabbitMQ.pwd=<encrypted>

# Email
email.host=smtp.office365.com
email.port=587
email.user=alerts@example.com
email.pwd=<encrypted>
```

### Step 4 — Handle errors in your application flows

In any error handler (`on-error-propagate`, `on-error-continue`), set `vars.error` and call the plugin flow:

```xml
<on-error-propagate>
    <ee:transform>
        <ee:variables>
            <ee:set-variable variableName="error"><![CDATA[
%dw 2.0
output application/java
---
{
    errorObj         : error,
    customErrorMsg   : null,
    errorReplay      : false,
    errorEmail       : {
        sub  : null,
        to   : "ops-team@example.com",
        cc   : null,
        body : null
    },
    errorIssueTicket : false,
    appDetails       : {
        appName  : app.name,
        flowName : flow.name,
        env      : vars.env default "DEV"
    }
}
            ]]></ee:set-variable>
        </ee:variables>
    </ee:transform>

    <!-- For RabbitMQ -->
    <flow-ref name="handleError-rabbitMQ" />

    <!-- OR for Kafka -->
    <flow-ref name="handleError-apacheKafka" />
</on-error-propagate>
```

### `vars.error` field reference

| Field | Type | Required | Description |
|---|---|---|---|
| `errorObj` | Error | Yes | The MuleSoft `error` object from the error handler scope |
| `customErrorMsg` | String | No | Override the default error description in notifications |
| `errorReplay` | Boolean | No | `true` routes to replay queue (stub in v1.0.0) |
| `errorEmail` | Object | No | `null` suppresses email; set `to` to enable |
| `errorEmail.sub` | String | No | Email subject (defaults to `[env]: [appName] - Exception Occurred`) |
| `errorEmail.to` | String | Yes* | Recipient address (*required if `errorEmail` is set) |
| `errorEmail.cc` | String | No | CC address (defaults to `to`) |
| `errorEmail.body` | String | No | Email body text (defaults to "Please contact Support Team") |
| `errorIssueTicket` | Boolean | No | `true` routes to ticket queue (stub in v1.0.0) |
| `appDetails.appName` | String | Yes | Use `app.name` |
| `appDetails.flowName` | String | Yes | Use `flow.name` |
| `appDetails.env` | String | Yes | Deployment environment label: `DEV`, `SIT`, `UAT`, `PROD` |

---

## Publishing to Anypoint Exchange

Use the provided deploy script (requires `ANYPOINT_ORG_ID`, `ANYPOINT_USERNAME`, `ANYPOINT_PASSWORD` env vars):

```bash
ANYPOINT_ORG_ID=<uuid> \
ANYPOINT_USERNAME=<user> \
ANYPOINT_PASSWORD=<pass> \
./scripts/deploy.sh
```

Or run Maven directly:

```bash
mvn deploy -Danypoint.org.id=<uuid> -Danypoint.username=<u> -Danypoint.password=<p>
```

> **Note:** Anypoint Exchange does not allow re-deploying the same version. Either increment the version in `pom.xml` or delete the previous asset from Exchange within 7 days before re-deploying.

### Local testing

To test locally without publishing to Exchange, comment out the `<resources>` exclusion block in `pom.xml` so that your local `config-dev.properties` is packaged:

```xml
<!-- Comment this block for local testing only — do NOT remove it -->
<!--
<resources>
    <resource>
        <directory>src/main/resources</directory>
        <excludes>
            <exclude>*.properties</exclude>
        </excludes>
        <filtering>false</filtering>
    </resource>
</resources>
-->
```

---

## Consulting Delivery Playbook

### Engagement checklist

1. **Assess messaging infrastructure** — confirm whether the client uses RabbitMQ, Kafka, or both. Import only the relevant flow variant.
2. **Collect SMTP credentials** — obtain and encrypt `email.pwd` using the client's Anypoint Secure Key before any deployment.
3. **Define queue topology** — create the four required queues/topics (`queue_errors`, `queue_errors_email`, `queue_errors_replay`, `queue_errors_issue_ticket`) in the client's broker before deploying the plugin.
4. **Configure environment labels** — agree on environment naming convention (`DEV`, `SIT`, `UAT`, `PROD`) and ensure `vars.env` is set consistently across all client applications.
5. **Deploy to Exchange** — use `scripts/deploy.sh` with client-specific `ANYPOINT_ORG_ID`. The plugin becomes available to all applications in that organization.
6. **Onboard client applications** — add the dependency and `<import>` to each application. Standard error handling wrapper takes ~30 minutes per application.
7. **Customize email template** — replace the banner placeholder in `emailTemplate.html` with the client's branding asset.
8. **Handover** — document the Secure Key used for property encryption in the client's secrets vault. Do not leave it in any file.

### Versioning strategy

- Increment **patch** (`1.0.x`) for bug fixes that do not change the `vars.error` contract.
- Increment **minor** (`1.x.0`) for additive features (new routing options, new consumer implementations).
- Increment **major** (`x.0.0`) for breaking changes to the `vars.error` payload schema.

---

## Release Notes

### v1.0.0 (Initial Release)

**Implemented:**
- Normalized error capture and queue publishing (RabbitMQ and Kafka)
- Orchestration fan-out via Scatter-Gather (replay, email, ticket routing)
- HTML email notification with configurable recipients, subject, and body
- Environment-tagged error payloads for operational triage

**Upcoming (v1.1.0):**
- Asynchronous error replay — resubmit failed messages to the originating application
- Issue ticket creation — auto-create tickets in Jira / ServiceNow via configurable connector

---

## IP Disclaimer

This plugin is proprietary consulting intellectual property. It is provided to clients under the terms of the applicable statement of work or license agreement. It is not officially supported by MuleSoft or Salesforce. All customization, maintenance, and support is the responsibility of the implementing party. Redistribution or resale without written authorization is prohibited.

---

## Author

Liem Nguyen — [liemstagram](https://github.com/liemstagram)
