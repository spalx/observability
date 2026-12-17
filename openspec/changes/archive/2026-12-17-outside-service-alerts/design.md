## Context

`http_client_request_duration_seconds` is the OpenTelemetry HTTP client histogram. It carries `server_address`,
`http_response_status_code` and `error_type`, and this server adds `product`. Six days of it, from four products
calling about 30 outside hosts, show:

- **Failures are rare.** In about 200,000 calls, 4 got no answer, a server error or a rate limit. Refused credentials
  (401, 403) are more common: some clients sign in again whenever a token expires, up to a quarter of one host's calls.
- **A call with no answer has no status code.** Its `error_type` depends on the client: `ECONNRESET`, `ENOTFOUND`,
  `Error`, `AbortError`, or a bare number, `23` for a timeout and `20` for an abort. When the headers arrive and the
  body doesn't, both a 200 and that `error_type` are set. An answered call has no `error_type`, or its status code in
  it. These were reproduced with both Node instrumentations.
- **The top finite bucket is 10 seconds.** One service's answers take 20 seconds in a daily batch, so a percentile
  reads 10 whatever happens.
- **Usual depends on the time of day.** That batch is seven times slower than the same service's other calls, every
  day at the same time.
- Most series are calls between a product's own services, on names with no dot.

## Goals / Non-Goals

**Goals:**
- Alert on any outside service, including one added later, without configuring it.
- One outage, one kind of email, with the service's name in it.

**Non-Goals:**
- Failures an answer carries in its body behind a 200. Only the product knows them, so they stay its own rules'.
- Products that report no outgoing calls. They need instrumentation first.

## Decisions

**Outside means a host name with a dot whose last part starts with a letter.** That leaves out container names and IP
addresses. A server's own public hosts look the same as outside ones, so they are named in `own_host_info`.

**Names come from a metric, not from the rules.** `outside_service_info{server_address, outside_service}` and
`own_host_info{server_address}` are recording rules in the untracked `env/prometheus/rules.d/`. The alerts join them
and fall back to the host name. The rules stay product-neutral, and an unnamed host still alerts. The names join late,
so renaming a host doesn't lose its history. Alternative: relabelling in the Collector, which would rewrite every
stored series.

**Failing is a fixed share, not a multiple of the past.** Over 3 failures of one kind in 15 minutes, and over 20% of
the calls to that host. The usual share is under 0.1%, so 20% is far above it. A learned baseline would accept an
outage as usual after a few days and resolve itself. Refused credentials need over 50%, because of the sign-ins above.
Other 4xx answers are the service working.

**A quiet service alerts on 3 failures in a row.** Under 4 calls in 15 minutes the first rule can never fire. So 3
failures of one kind with no other outcome in 6 hours fire too, and the first answer resolves it.

**Slow is an average, over 30 minutes and at least 10 answered calls.** Averages don't stop at the top bucket. Calls
with no answer are left out: those are failures. It fires when the average is over a second and over three times the
usual one, for 10 minutes. Usual is the greater of:
- the median of these averages over a week, ending a day ago, so a slowdown isn't its own baseline for a day;
- the highest between 23 and 25 hours ago, which allows for daily batches and a clock change.

With no history a day old there is no usual, and nothing fires for a new host's first day. Replayed over the six days,
it fires for one real slowdown of nearly three hours (0.06 to 2.7 seconds) and one short one, and not for the batches.

**Slow yields to failing.** A host that is failing doesn't also alert as slow.

**The rules and dashboard are this server's, not the shared services'.** They are useful where several products'
calls meet, next to the backup rules, and the names file belongs to the machine. Perses gets the dashboard as one
mounted file beside the shared ones.

**Two recorded series are an interface.** A product's own rules may read `outside_calls:failing:share` to stay quiet
about an outage this alert already names.

## Risks / Trade-offs

- [A product's own burst of calls can queue in its client and look like a slow service] → The same hour a day
  earlier covers daily bursts. A monthly one may alert, and the description says to check the call volume.
- [A slowdown longer than a day becomes usual, and the alert resolves] → It has been emailed every 4 hours by then,
  and the dashboard keeps showing it.
- [Two names for one host break the join, and its rules stop] → The example says one line per host, and the rule's
  own error shows as Prometheus rule failures.

## Migration Plan

1. Merge and pull on the server. Copy `env/prometheus/outside-services.yml.example` to
   `env/prometheus/rules.d/outside-services.yml` and fill it in.
2. Recreate Prometheus and Perses. `OutsideServiceFailing` works at once, `OutsideServiceSlow` after a day.
3. Rollback: revert and recreate both. Nothing is stored that anything else needs.
