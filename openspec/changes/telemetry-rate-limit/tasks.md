## 1. Limit

- [x] 1.1 `limit_req_zone` keyed by the product the token maps to, 20 r/s, burst 200, `nodelay`, status `429`
- [x] 1.2 Check: locally, 300 simultaneous pushes from one product give about 200 `200`s and the rest `429`; a push
      without a token still gets `401`; a push two seconds later is accepted

## 2. Deploy

- [ ] 2.1 On the server: pull, recreate the proxy (its config is a single-file mount), and check every product's
      pushes still answer `200` and none `429`
