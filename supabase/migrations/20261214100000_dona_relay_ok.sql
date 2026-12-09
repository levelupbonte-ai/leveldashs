-- The dashboard answers Gemini calls for the showcase's Dona relay (photos,
-- PDFs, web search), so the Gemini keys stay on the dashboard project only.
-- The relay proves itself with its DONA_RELAY_KEY: this says yes or no, nothing else.
create or replace function public.dona_relay_ok(p_key text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.dona_key_ok(p_key);
$$;
revoke all on function public.dona_relay_ok(text) from public;
grant execute on function public.dona_relay_ok(text) to anon, authenticated;
