## ADDED Requirements

### Requirement: A server adds its products' own rules and dashboards
Prometheus SHALL load every rule file in the server's untracked `env/prometheus/rules.d/`, besides the shared rules
and the server's own. Perses SHALL provision every dashboard in the untracked `env/perses/provisioning.d/`. With the
folders empty, the server SHALL run as before. A product's own rules SHALL keep its `product` label like the shared
ones.

#### Scenario: A product's business alerts
- **WHEN** `env/prometheus/rules.d/` holds a product's rule file and Prometheus is recreated
- **THEN** Prometheus evaluates its rules, and an alert from them names the product

#### Scenario: A product's dashboard
- **WHEN** `env/perses/provisioning.d/dashboards/` holds a dashboard and Perses is recreated
- **THEN** the dashboard is listed in Perses beside the shared ones
