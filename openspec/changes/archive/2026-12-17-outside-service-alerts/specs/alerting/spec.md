## ADDED Requirements

### Requirement: An outside service that fails alerts
Prometheus SHALL fire `OutsideServiceFailing`, a warning, per product, outside host and kind of failure, when within
15 minutes over 3 calls to the host failed that way and they were over 20% of the calls to it. A refused credential
SHALL need over 50%. It SHALL also fire when at least 3 calls failed that way within 6 hours and no call to the host
ended in any other way. The kinds SHALL be: no answer (a timeout, a connection error or a body that never arrived),
server error (5xx), rate limited (429) and credentials refused (401, 403). Any other answer SHALL NOT count as a
failure. The rules SHALL name no service, and SHALL leave out host names with no dot, IP addresses, and hosts the
server names as its own.

#### Scenario: A gateway stops answering
- **WHEN** 5 of alpha's 10 calls to `api.pay.example` time out within 15 minutes
- **THEN** `OutsideServiceFailing` fires for alpha and that host, with the kind `no answer`

#### Scenario: A few failures on a busy service
- **WHEN** 5 of 1,000 calls to a host fail within 15 minutes
- **THEN** it doesn't fire

#### Scenario: A quiet service
- **WHEN** a host gets 3 calls in 6 hours and all get a 503
- **THEN** it fires, and it resolves once a call is answered

#### Scenario: One failure on a quiet service
- **WHEN** a host's only call in 6 hours fails
- **THEN** it doesn't fire

#### Scenario: Normal answers
- **WHEN** every call to a host is answered 200, 404 or 422, whatever its body says
- **THEN** it doesn't fire

#### Scenario: Signing in again
- **WHEN** a quarter of the calls to a host get a 401 and the rest succeed
- **THEN** it doesn't fire

#### Scenario: A product's own services
- **WHEN** every call to `orders`, `10.0.0.5` or a host the server names as its own fails
- **THEN** it doesn't fire

### Requirement: An outside service that slows down alerts
Prometheus SHALL fire `OutsideServiceSlow`, a warning, per product and outside host, when for 10 minutes the host's
average answer time over 30 minutes is over 1 second and over 3 times its usual, with at least 10 answered calls in
the 30 minutes. Usual SHALL be the greater of the median of that average over the week ending a day ago, and its
highest value between 23 and 25 hours ago. A host with no average from over a day ago SHALL NOT fire. A host for which
`OutsideServiceFailing` holds for the same product SHALL NOT fire. Calls that got no answer SHALL NOT count.

#### Scenario: A service slows down
- **WHEN** a host that usually answers in 0.2 seconds takes 2 seconds for 45 minutes
- **THEN** `OutsideServiceSlow` fires, naming the product, the average and the usual

#### Scenario: A daily batch
- **WHEN** a host takes 20 seconds during a batch that runs at the same time every day, and 3 seconds otherwise
- **THEN** it doesn't fire

#### Scenario: Too few calls
- **WHEN** 5 calls in 30 minutes each take 10 times the usual
- **THEN** it doesn't fire

### Requirement: Alerts about an outside service name it
Both alerts SHALL carry the labels `product`, `server_address` and `outside_service`. `outside_service` SHALL be the
name the server's untracked rules give the host in `outside_service_info`, or the host itself. The summary SHALL name
the service, the product, and the kind of failure or the average and usual times.

#### Scenario: A named host
- **WHEN** the server names `api.pay.example` "Example Pay" and it fails for alpha
- **THEN** the email's summary names Example Pay, alpha and the kind of failure

#### Scenario: An unnamed host
- **WHEN** a host with no name fails
- **THEN** the alert fires with the host as the service's name
