## MODIFIED Requirements

### Requirement: Each product's traces are kept apart, masked, for 7 days or 10 GiB
Each product SHALL have its own Jaeger, which stores its traces under the product's own index prefix,
`<product>-jaeger-span-*` and `<product>-jaeger-service-*`. The Collector SHALL mask spans the same way the shared
Collector does before sending them. Each product's traces SHALL be kept 7 days, or until they reach its trace cap,
without deleting another product's traces. A product's trace cap SHALL be 10 GiB unless `TRACE_CAPS_GIB` in
`env/.env` names the product with another whole number of GiB, from 1 to 1000. Generating the configuration SHALL fail,
naming the pair, when `TRACE_CAPS_GIB` names a product that isn't in `PRODUCTS` or gives a size outside that range.

#### Scenario: An alpha trace
- **WHEN** an alpha service sends a span whose URL holds a query string
- **THEN** alpha's Jaeger shows the span without the query string, and no other product's Jaeger shows it

#### Scenario: One product with a bigger cap
- **WHEN** `PRODUCTS="alpha beta"` and `TRACE_CAPS_GIB="alpha=40"`
- **THEN** alpha's traces are kept until they reach 40 GiB, and beta's until they reach 10 GiB

#### Scenario: A cap for a product the server doesn't receive
- **WHEN** `TRACE_CAPS_GIB="gamma=40"` and gamma isn't in `PRODUCTS`
- **THEN** generating the configuration fails and names `gamma=40`
