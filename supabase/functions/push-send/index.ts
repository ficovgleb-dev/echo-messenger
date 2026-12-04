import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-echo-webhook-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return Response.json({ error: "Method not allowed" }, { status: 405, headers: corsHeaders });
  }

  const webhookSecret = Deno.env.get("ECHO_WEBHOOK_SECRET");
  if (!webhookSecret || req.headers.get("x-echo-webhook-secret") !== webhookSecret) {
    return Response.json({ error: "Unauthorized" }, { status: 401, headers: corsHeaders });
  }

  try {
    const event = await req.json();
    const message = event?.record;
    if (!message?.id || !message?.conversation_id || !message?.sender_id) {
      return Response.json({ ok: true, skipped: true }, { headers: corsHeaders });
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const publicKey = Deno.env.get("VAPID_PUBLIC_KEY")!;
    const privateKey = Deno.env.get("VAPID_PRIVATE_KEY")!;
    const subject = Deno.env.get("VAPID_SUBJECT") || "mailto:admin@example.com";

    webpush.setVapidDetails(subject, publicKey, privateKey);
    const admin = createClient(supabaseUrl, serviceKey);

    const [{ data: sender }, { data: members }] = await Promise.all([
      admin.from("profiles").select("username").eq("id", message.sender_id).maybeSingle(),
      admin.from("conversation_members").select("user_id").eq("conversation_id", message.conversation_id).neq("user_id", message.sender_id)
    ]);

    const recipientIds = (members || []).map((member: { user_id: string }) => member.user_id);
    if (!recipientIds.length) return Response.json({ ok: true, sent: 0 }, { headers: corsHeaders });

    const { data: subscriptions, error } = await admin
      .from("push_subscriptions")
      .select("id,user_id,endpoint,p256dh,auth")
      .in("user_id", recipientIds);
    if (error) throw error;

    const title = sender?.username ? "@" + sender.username : "Новое сообщение";
    const body = String(message.content || "Вам пришло новое сообщение").slice(0, 180);
    let sent = 0;
    const staleIds: string[] = [];

    await Promise.all((subscriptions || []).map(async (subscription: any) => {
      try {
        await webpush.sendNotification({
          endpoint: subscription.endpoint,
          keys: { p256dh: subscription.p256dh, auth: subscription.auth },
        }, JSON.stringify({
          title,
          body,
          tag: "echo-" + message.conversation_id,
          url: "./"
        }));
        sent++;
      } catch (error) {
        if ((error as { statusCode?: number }).statusCode === 404 ||
            (error as { statusCode?: number }).statusCode === 410) {
          staleIds.push(subscription.id);
        } else {
          console.error("Push delivery failed:", error);
        }
      }
    }));

    if (staleIds.length) {
      await admin.from("push_subscriptions").delete().in("id", staleIds);
    }

    return Response.json({ ok: true, sent }, { headers: corsHeaders });
  } catch (error) {
    console.error(error);
    return Response.json({ error: "Push delivery failed" }, { status: 500, headers: corsHeaders });
  }
});