# ECHO Web Push setup

This branch adds the browser-side subscription flow and the Supabase sender. Push delivery is not active until the deployment steps below are completed.

## 1. Generate VAPID keys

Generate a VAPID key pair with a trusted Web Push tool or locally with the `web-push` package:

```bash
npx web-push generate-vapid-keys
```

Keep the private key secret. Never commit it or put it in browser code.

## 2. Configure Supabase Edge Function secrets

In Supabase Dashboard → Edge Functions → Secrets, set:

- `SUPABASE_SERVICE_ROLE_KEY`: the project's service-role key (server-side only)
- `VAPID_PUBLIC_KEY`: generated public VAPID key
- `VAPID_PRIVATE_KEY`: generated private VAPID key
- `VAPID_SUBJECT`: a contact URI such as `mailto:you@example.com`
- `ECHO_WEBHOOK_SECRET`: a long random secret used to authenticate the database webhook

## 3. Deploy the Edge Function

Deploy `supabase/functions/push-send/index.ts` as function `push-send`. Disable platform JWT verification only if the function is protected by the `x-echo-webhook-secret` header as implemented here. Set that header on the database webhook.

## 4. Apply the database migration

Apply `supabase/migrations/202612040001_create_push_subscriptions.sql` to the Supabase project.

## 5. Create a Database Webhook

In Supabase Dashboard → Database → Webhooks, create an INSERT webhook on `public.messages`:

- URL: `https://rxkujvqysxwgyitbagml.supabase.co/functions/v1/push-send`
- Method: POST
- Header: `x-echo-webhook-secret: <the ECHO_WEBHOOK_SECRET value>`
- Payload: the standard database webhook payload (including `record`)

Do not expose the webhook secret in the client or GitHub.

## 6. Configure the browser public key

Set the generated **public** VAPID key in `index.html` at `VAPID_PUBLIC_KEY`. It is public by design. Then publish the branch to GitHub Pages.

## 7. Test

1. Open ECHO over HTTPS.
2. Sign in, open Settings and tap “Включить уведомления”.
3. Allow notifications in the browser/OS prompt.
4. Repeat on each phone/browser profile.
5. Send a message from a different account and confirm a push arrives when ECHO is in the background.

On iPhone, the site must be installed on the Home Screen and run as a web app; notifications require iOS/iPadOS 16.4 or newer. Sound is controlled by iOS/Android notification settings and Focus modes, not by the website.

## Notes

- The app must be served from HTTPS.
- Browser notification permission must be granted separately on each device.
- A push notification can be delayed or suppressed by OS power, Focus, or notification settings.
- The service worker uses a generic app icon placeholder; replace it with ECHO's real square PNG icons when available.
