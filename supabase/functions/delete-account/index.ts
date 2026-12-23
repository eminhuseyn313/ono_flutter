// Deletes the signed-in person's account: their sign-in and, through the
// table's `on delete cascade`, their synced copy in personal_system.
// The App Store asks that an account made in an app can be deleted in it.
//
// Deploy: supabase functions deploy delete-account
// SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY are set by
// Supabase for every function; nothing else is needed.

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });

  try {
    const url = Deno.env.get("SUPABASE_URL") ?? "";
    // Only the account the bearer token belongs to, never one named in
    // the request: ask Supabase Auth who is calling.
    const who = await fetch(`${url}/auth/v1/user`, {
      headers: {
        Authorization: req.headers.get("Authorization") ?? "",
        apikey: Deno.env.get("SUPABASE_ANON_KEY") ?? "",
      },
    });
    if (!who.ok) return json({ error: "Sign in to delete your account." }, 401);
    const user = await who.json();
    const id = typeof user?.id === "string" ? user.id : "";
    if (!/^[0-9a-f-]{36}$/i.test(id)) {
      return json({ error: "Sign in to delete your account." }, 401);
    }

    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const gone = await fetch(`${url}/auth/v1/admin/users/${id}`, {
      method: "DELETE",
      headers: { Authorization: `Bearer ${service}`, apikey: service },
    });
    if (!gone.ok && gone.status !== 404) {
      return json({ error: "The account could not be deleted. Try again." }, 502);
    }
    return json({ deleted: true });
  } catch (_) {
    return json({ error: "The account could not be deleted. Try again." }, 500);
  }
});
