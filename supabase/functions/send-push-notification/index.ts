
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "content-type, x-push-secret",
};

function jsonResponse(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
    },
  });
}

function base64Url(bytes: Uint8Array): string {
  let binary = "";

  for (const byte of bytes) {
    binary += String.fromCharCode(byte);
  }

  return btoa(binary)
    .replace(/=/g, "")
    .replace(/\+/g, "-")
    .replace(/\//g, "_");
}

async function getFirebaseAccessToken() {
  const projectId = Deno.env.get("FIREBASE_PROJECT_ID");
  const clientEmail = Deno.env.get("FIREBASE_CLIENT_EMAIL");
  const privateKey = Deno.env.get("FIREBASE_PRIVATE_KEY");

  if (!projectId || !clientEmail || !privateKey) {
    throw new Error("Firebase credentials are missing.");
  }

  const encoder = new TextEncoder();
  const now = Math.floor(Date.now() / 1000);

  const header = {
    alg: "RS256",
    typ: "JWT",
  };

  const payload = {
    iss: clientEmail,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  };

  const unsignedToken =
    `${base64Url(encoder.encode(JSON.stringify(header)))}.` +
    `${base64Url(encoder.encode(JSON.stringify(payload)))}`;

  const pem = privateKey
    .replace(/\\n/g, "\n")
    .replace("-----BEGIN PRIVATE KEY-----", "")
    .replace("-----END PRIVATE KEY-----", "")
    .replace(/\s/g, "");

  const keyBytes = Uint8Array.from(
    atob(pem),
    (character) => character.charCodeAt(0),
  );

  const cryptoKey = await crypto.subtle.importKey(
    "pkcs8",
    keyBytes,
    {
      name: "RSASSA-PKCS1-v1_5",
      hash: "SHA-256",
    },
    false,
    ["sign"],
  );

  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    cryptoKey,
    encoder.encode(unsignedToken),
  );

  const jwt =
    `${unsignedToken}.${base64Url(new Uint8Array(signature))}`;

  const response = await fetch(
    "https://oauth2.googleapis.com/token",
    {
      method: "POST",
      headers: {
        "Content-Type": "application/x-www-form-urlencoded",
      },
      body: new URLSearchParams({
        grant_type:
          "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion: jwt,
      }),
    },
  );

  if (!response.ok) {
    throw new Error(
      `Firebase authentication failed: ${await response.text()}`,
    );
  }

  const result = await response.json();

  return {
    accessToken: result.access_token as string,
    projectId,
  };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed." }, 405);
  }

  try {
    // Authenticate the trusted server-side caller.
    const expectedSecret = Deno.env.get("PUSH_FUNCTION_SECRET");
    const providedSecret = req.headers.get("x-push-secret");

    if (
      !expectedSecret ||
      !providedSecret ||
      providedSecret !== expectedSecret
    ) {
      return jsonResponse({ error: "Unauthorized." }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

    if (!supabaseUrl || !serviceRoleKey) {
      throw new Error("Supabase server credentials are missing.");
    }

    const supabase = createClient(
      supabaseUrl,
      serviceRoleKey,
    );

    const body = await req.json();

    const userId = body.user_id;
    const title = body.title;
    const messageBody = body.body;
    const suppliedData = body.data ?? {};

    if (
      typeof userId !== "string" ||
      typeof title !== "string" ||
      typeof messageBody !== "string" ||
      !userId.trim() ||
      !title.trim() ||
      !messageBody.trim()
    ) {
      return jsonResponse({
        error: "user_id, title and body are required.",
      }, 400);
    }

    if (
      typeof suppliedData !== "object" ||
      suppliedData === null ||
      Array.isArray(suppliedData)
    ) {
      return jsonResponse({ error: "Invalid notification data." }, 400);
    }

    // Convert all custom data values to strings for FCM.
    const notificationData: Record<string, string> = {};

    for (const [key, value] of Object.entries(suppliedData)) {
      if (typeof value === "object" && value !== null) {
        return jsonResponse({
          error: "Notification data values must be simple values.",
        }, 400);
      }

      notificationData[key] = String(value);
    }

    // Save notification history.
    const { error: insertError } = await supabase
      .from("notifications")
      .insert({
        user_id: userId,
        title,
        body: messageBody,
        is_read: false,
      });

    if (insertError) {
      throw insertError;
    }

    // Find all devices registered to this user.
    const { data: devices, error: deviceError } = await supabase
      .from("device_tokens")
      .select("installation_id")
      .eq("user_id", userId);

    if (deviceError) {
      throw deviceError;
    }

    if (!devices || devices.length === 0) {
      return jsonResponse({
        success: true,
        saved: true,
        message: "Notification saved. No registered devices found.",
        delivered: 0,
      });
    }

    const { accessToken, projectId } =
      await getFirebaseAccessToken();

    // Send to every registered device.
    const results = await Promise.all(
      devices.map(async (device) => {
        try {
          const response = await fetch(
            `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
            {
              method: "POST",
              headers: {
                Authorization: `Bearer ${accessToken}`,
                "Content-Type": "application/json",
              },
              body: JSON.stringify({
                message: {
                  fid: device.installation_id,
                  notification: {
                    title,
                    body: messageBody,
                  },
                  data: notificationData,
                  android: {
                    priority: "high",
                    notification: {
                      channel_id: "service_link_notifications",
                    },
                  },
                },
              }),
            },
          );

          const responseText = await response.text();

          return {
            success: response.ok,
            result: responseText,
          };
        } catch (error) {
          return {
            success: false,
            result: String(error),
          };
        }
      }),
    );

    const delivered = results.filter(
      (result) => result.success,
    ).length;

    return jsonResponse({
      success: true,
      saved: true,
      totalDevices: devices.length,
      delivered,
      results,
    });
  } catch (error) {
    console.error("Push notification error:", error);

    return jsonResponse({
      error: String(error),
    }, 500);
  }
});
