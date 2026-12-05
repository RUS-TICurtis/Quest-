import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { corsHeaders } from "../_shared/cors.ts";
import { verifyAuth } from "../_shared/supabase.ts";

let cachedWorkingModel: string | null = null;

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method Not Allowed" }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  try {
    const user = await verifyAuth(req);
    if (user.is_anonymous) {
      return new Response(
        JSON.stringify({ error: "Forbidden: authenticated account required" }),
        { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const geminiApiKey = Deno.env.get("GEMINI_API_KEY");
    if (!geminiApiKey) {
      return new Response(
        JSON.stringify({ error: "GEMINI_API_KEY is not configured on server" }),
        { status: 503, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const body = await req.json();
    const contents = body?.contents;
    const systemPrompt = typeof body?.systemPrompt === "string" ? body.systemPrompt : "";

    if (!Array.isArray(contents) || contents.length === 0) {
      return new Response(
        JSON.stringify({ error: "Missing required parameter: contents" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const payload = {
      ...(systemPrompt
        ? { systemInstruction: { parts: [{ text: systemPrompt }] } }
        : {}),
      contents,
      generationConfig: {
        temperature: 0.75,
        maxOutputTokens: 512,
      },
    };

    const models = [
      ...(cachedWorkingModel ? [cachedWorkingModel] : []),
      "gemini-flash-latest",
      "gemini-2.5-flash-lite",
      "gemini-2.5-flash",
      "gemini-2.0-flash",
    ];
    for (const model of models) {
      const url = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${geminiApiKey}`;
      const res = await fetch(url, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });

      if (!res.ok) {
        console.error(`[cortex-ai] Model ${model} returned ${res.status}`);
        continue;
      }

      const data = await res.json();
      const rawText = data?.candidates?.[0]?.content?.parts?.[0]?.text?.trim();
      if (rawText) {
        cachedWorkingModel = model;
        return new Response(JSON.stringify({ text: rawText, model }), {
          status: 200,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
    }

    // Dynamic fallback: discover available generateContent models for this API key
    try {
      const listRes = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models?key=${geminiApiKey}`
      );
      if (listRes.ok) {
        const listData = await listRes.json();
        const available = (listData?.models ?? [])
          .filter((m: { supportedGenerationMethods?: string[]; name?: string }) =>
            Array.isArray(m.supportedGenerationMethods) &&
            m.supportedGenerationMethods.includes("generateContent") &&
            typeof m.name === "string"
          )
          .map((m: { name: string }) => m.name.replace(/^models\//, ""))
          .sort((a: string, b: string) =>
            (b.includes("flash") ? 1 : 0) - (a.includes("flash") ? 1 : 0)
          );

        for (const model of available.slice(0, 3)) {
          const res = await fetch(
            `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${geminiApiKey}`,
            {
              method: "POST",
              headers: { "Content-Type": "application/json" },
              body: JSON.stringify(payload),
            }
          );
          if (!res.ok) continue;
          const data = await res.json();
          const rawText = data?.candidates?.[0]?.content?.parts?.[0]?.text?.trim();
          if (rawText) {
            return new Response(JSON.stringify({ text: rawText, model }), {
              status: 200,
              headers: { ...corsHeaders, "Content-Type": "application/json" },
            });
          }
        }
      }
    } catch (discoverErr) {
      console.error("[cortex-ai] Model discovery failed:", discoverErr);
    }

    return new Response(
      JSON.stringify({ error: "All Gemini models failed to generate a response" }),
      { status: 502, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : "Internal error";
    const status = message.startsWith("Unauthorized") || message.startsWith("Missing") ? 401 : 500;
    return new Response(JSON.stringify({ error: message }), {
      status,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
