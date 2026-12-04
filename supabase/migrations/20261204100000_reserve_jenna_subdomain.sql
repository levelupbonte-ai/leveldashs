-- Reserve "jenna" (Tattoos by Jenna, on jenna.levelstudio.page) for free sites.
-- domain), next to the free sites. Their names are reserved so no free site can
-- take them: antojoslocos, houseofvahn, aurelia, levelmovie, levelflight, mdsj,
-- elikia, plus missbeauty, resto and travel for the templates still to move.
create or replace function private.site_subdomain_reserved(p_sub text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_sub = any (array[
    'www','app','api','admin','administrator','dashboard','studio','levelup','levelstudio',
    'mail','email','smtp','imap','pop','ftp','webmail','mx','ns','ns1','ns2','dns',
    'support','help','status','docs','blog','news','shop','store','cdn','static','assets',
    'img','images','media','files','login','signin','signup','register','account','accounts',
    'auth','oauth','sso','secure','security','billing','pay','payment','payments','checkout',
    'bank','paypal','square','stripe','apple','google','microsoft','facebook','instagram',
    'whatsapp','amazon','netflix','root','test','demo','staging','dev','preview','sites','site',
    'abuse','postmaster','hostmaster','webmaster','noreply','no-reply','official','verify',
    'update','wallet','crypto',
    -- portfolio and template sites (+ jenna, 2026-12-04)
    'antojoslocos','houseofvahn','aurelia','levelmovie','levelflight','mdsj','elikia',
    'missbeauty','resto','travel','jenna'
  ])
  or p_sub ~ '^(levelup|level-up|lvlup)';
$$;

revoke all on function private.site_subdomain_reserved(text) from public, anon, authenticated;
