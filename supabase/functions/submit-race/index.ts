// Supabase Edge Function: submit-race
// Validates race telemetry server-side before committing rewards via trusted Postgres RPC.
// Deploy with: supabase functions deploy submit-race

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return new Response(JSON.stringify({ error: 'Missing Authorization header' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
    const supabaseAnonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';

    const userClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const { data: authData, error: authErr } = await userClient.auth.getUser();
    if (authErr || !authData?.user) {
      return new Response(JSON.stringify({ error: 'Invalid or expired session' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const body = await req.json();
    const {
      race_id,
      final_position,
      correct_chars,
      incorrect_chars,
      best_combo,
      client_time_ms,
      ghost_data = null,
      career_rival_id = null,
    } = body ?? {};

    // Basic input sanity & anti-cheat bounds at Edge layer
    if (
      typeof race_id !== 'string' ||
      !Number.isInteger(final_position) || final_position < 1 || final_position > 8 ||
      !Number.isInteger(correct_chars) || correct_chars < 0 || correct_chars > 20000 ||
      !Number.isInteger(incorrect_chars) || incorrect_chars < 0 || incorrect_chars > 20000 ||
      !Number.isInteger(best_combo) || best_combo < 0 || best_combo > 20000 ||
      !Number.isInteger(client_time_ms) || client_time_ms < 2500
    ) {
      return new Response(JSON.stringify({ error: 'Invalid race telemetry payload' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const estWpm = (correct_chars / 5) / (client_time_ms / 60000);
    if (estWpm > 225) {
      return new Response(JSON.stringify({ error: 'Suspicious WPM rejected by Edge anti-cheat' }), {
        status: 422,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    // Execute atomic server-side DB verification, reward calculation, and stat update
    const { data, error } = await userClient.rpc('submit_race_result', {
      p_race_id: race_id,
      p_final_position: final_position,
      p_correct_chars: correct_chars,
      p_incorrect_chars: incorrect_chars,
      p_best_combo: best_combo,
      p_client_time_ms: client_time_ms,
      p_ghost_data: ghost_data,
      p_career_rival_id: career_rival_id,
    });

    if (error) {
      return new Response(JSON.stringify({ error: error.message }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    return new Response(JSON.stringify({ verified: true, result: data }), {
      status: 200,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: (err as Error).message || 'Unexpected error' }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
