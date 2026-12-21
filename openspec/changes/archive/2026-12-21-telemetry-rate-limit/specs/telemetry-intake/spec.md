## ADDED Requirements

### Requirement: One product's flood of requests doesn't reach the others
The endpoint SHALL accept at most 20 requests a second from each product, counted by the product its token belongs
to, with bursts of up to 200. Requests past that SHALL be refused with `429` before they reach the Collector, and
SHALL NOT count against any other product.

#### Scenario: An agent stuck in a loop
- **WHEN** alpha's agent sends 300 pushes at once
- **THEN** about 200 are accepted and the rest are refused with `429`, while beta's pushes are all accepted

#### Scenario: Back under the limit
- **WHEN** alpha stops for a few seconds and then pushes again
- **THEN** its push is accepted
