# BMW Light Studio log receiver (Cloudflare Workers)

This small HTTPS receiver stores complete diagnostic reports in Cloudflare Workers KV.
It returns HTTP 2xx only after the report has been stored. Repeated requests with the
same `Idempotency-Key` are acknowledged without creating duplicate records.

## One-time deployment

Requirements: a Cloudflare account and Node.js/npm on a computer.

1. Install Wrangler: `npm install --global wrangler`
2. Sign in: `wrangler login`
3. From this directory create storage:
   `wrangler kv namespace create BMW_LIGHT_STUDIO_LOGS`
4. Copy the returned namespace ID into `wrangler.toml`, replacing
   `REPLACE_WITH_KV_NAMESPACE_ID`.
5. Create a long random token (at least 32 characters), for example:
   `openssl rand -hex 32`
6. Set it as a Worker secret:
   `wrangler secret put LOG_TOKEN`
   Paste the token when prompted. Do not commit the token to GitHub.
7. Deploy:
   `wrangler deploy`

Wrangler prints a URL similar to
`https://bmw-light-studio-log-receiver.<account>.workers.dev`.

## Configure the iPhone app

In BMW Light Studio, enter the full endpoint URL:

`https://bmw-light-studio-log-receiver.<account>.workers.dev/api/diagnostics`

Paste the same random token into the app's access-token field and tap
**Сохранить сервер**. The app stores the token in iOS Keychain and sends it as
`Authorization: Bearer ...`. Do not send the token in a URL or publish it.

## Verify

Open `https://bmw-light-studio-log-receiver.<account>.workers.dev/health`.
The response should be JSON with `ok: true`.

A successful POST returns HTTP 201 on first storage or HTTP 200 for a duplicate.
The app removes a report from its local outbox only after a 2xx response.

Reports can be read by an authorized administrative tool using the KV namespace:
keys are `report:<reportID>`. Never expose the KV namespace or LOG_TOKEN publicly.

## Important limits

- This deployment is owned by the app operator, not by this repository.
- The Worker and KV namespace must be deployed in the user's Cloudflare account.
- If the Worker or KV is unavailable, the iPhone app retains the report and retries.
- The app's current CI artifact is unsigned; installing on a physical iPhone still
  requires signing with an Apple development/distribution identity.
