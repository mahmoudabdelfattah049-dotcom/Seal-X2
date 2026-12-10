import { createClient } from "npm:@supabase/supabase-js@2";
import { AccessToken } from "npm:livekit-server-sdk@2.20.2";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const authorization = req.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) return json({ error: "Unauthorized" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const publishableKey = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const livekitUrl = Deno.env.get("LIVEKIT_URL");
  const livekitApiKey = Deno.env.get("LIVEKIT_API_KEY");
  const livekitApiSecret = Deno.env.get("LIVEKIT_API_SECRET");

  if (!supabaseUrl || !publishableKey || !serviceRoleKey) {
    return json({ error: "Backend authentication is not configured" }, 503);
  }
  if (!livekitUrl || !livekitApiKey || !livekitApiSecret) {
    return json({ error: "Calling service has not been configured" }, 503);
  }

  const userClient = createClient(supabaseUrl, publishableKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authData, error: authError } = await userClient.auth.getUser();
  if (authError || !authData.user) return json({ error: "Unauthorized" }, 401);

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: profile, error: profileError } = await admin
    .from("mc_profiles")
    .select("user_id")
    .eq("user_id", authData.user.id)
    .maybeSingle();

  if (profileError || !profile) return json({ error: "This account is not registered for this chat" }, 403);

  const [{ count: profileCount, error: profilesError }, { count: consentCount, error: consentsError }] =
    await Promise.all([
      admin.from("mc_profiles").select("user_id", { count: "exact", head: true }),
      admin.from("mc_retention_consents").select("user_id", { count: "exact", head: true }),
    ]);

  if (profilesError || consentsError) return json({ error: "Unable to verify chat access" }, 503);
  if (profileCount !== 2 || consentCount !== 2) {
    return json({ error: "Both chat accounts must finish setup before calling is enabled" }, 403);
  }

  const roomName = "my-chat-pair";
  const accessToken = new AccessToken(livekitApiKey, livekitApiSecret, {
    identity: authData.user.id,
    ttl: "10m",
  });
  accessToken.addGrant({
    roomJoin: true,
    room: roomName,
    canPublish: true,
    canSubscribe: true,
  });

  const token = await accessToken.toJwt();
  return json({ serverUrl: livekitUrl, token, roomName });
});
