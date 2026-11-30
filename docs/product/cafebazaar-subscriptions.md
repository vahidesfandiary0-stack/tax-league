# CafeBazaar subscription workflow

## Required server configuration

Set the following values in the server's secret environment. Never commit real values to Git:

- `BAZAAR_CLIENT_ID`
- `BAZAAR_CLIENT_SECRET`
- `BAZAAR_REFRESH_TOKEN`
- `BAZAAR_PACKAGE_NAME=ir.raqtiva.tax_league`

The credentials must belong to the developer account that owns the app in CafeBazaar Pishkhan. The server fails closed with HTTP 503 when credentials are absent or token acquisition fails. Do not copy the existing Pishkhan webhook/API secret into these OAuth fields unless CafeBazaar explicitly identifies it as the matching credential.

## Product mapping

| Subscription period | CafeBazaar product ID |
| --- | --- |
| monthly | `raqtiva_monthly` |
| quarterly | `raqtiva_quarterly` |
| annual | `raqtiva_annual` |

The API reads the active plan and price from the existing `SubscriptionPlan` row. It does not create duplicate plans or accept a client-supplied price.

## Customer flow

1. The Android app loads `GET /api/v1/payments/plans/` and `GET /api/v1/payments/subscription/me/`.
2. Before opening the Bazaar purchase sheet, the app requests `POST /api/v1/payments/bazaar/orders/` with the selected `product_id`.
3. The app launches the native subscription flow with Poolakey.
4. The app sends the server order UUID as the Poolakey `developerPayload`; the raw purchase token is held only in Android secure storage if server verification must be retried.
5. The app submits the token to `POST /api/v1/payments/bazaar/orders/<uuid>/verify/`.
6. The backend obtains an OAuth access token, verifies the subscription directly with CafeBazaar, checks the product/order/account match, and only then creates the subscription entitlement.
7. `POST /api/v1/payments/bazaar/restore/` re-verifies a purchase already bound to the same RAQTIVA account.

## Security guarantees

- Raw purchase tokens are never written to the database; only SHA-256 digests are stored.
- A purchase token cannot be attached to a second order or another RAQTIVA account.
- The server checks the Bazaar payment state, authoritative purchase/expiry timestamps, and exact `developerPayload=raqtiva:<order-uuid>` binding; the client cannot grant itself access or transfer a token to a different order.
- Linked replacement tokens revoke the previous entitlement for the same account.
- Subscription entitlements do not alter league rank, XP, night-exam score, or the free Top 5 records.
- Missing credentials, invalid tokens, expired subscriptions, mismatched SKUs, and cross-account restore attempts fail closed.

## Release prerequisites

- Confirm the three SKUs are configured as subscriptions in Pishkhan with the approved prices and durations.
- Add the real OAuth credentials to the production secret environment, not this repository.
- Run the PostgreSQL migration rehearsal and backend tests before deployment.
- Test purchase, interrupted verification retry, restore, renewal, linked-token replacement, and expired/refunded states using a CafeBazaar test account.
- Do not publish a new Android release until the official signed build and real device purchase tests pass.

The restore endpoint can recover a token missing from local secure storage only when CafeBazaar's server-verified developer payload points to an existing CafeBazaar order owned by the requesting RAQTIVA account. It never allows a user to claim an order created for another account or a token with no matching server-side order.
