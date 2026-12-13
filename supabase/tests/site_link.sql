-- Address of a connected site: refused platforms, proof, change, isolation
-- (migration 20261217100000). Always rolls back; the exception is the report.
DO $$
DECLARE
  u_a uuid := gen_random_uuid(); u_b uuid := gen_random_uuid(); u_v uuid := gen_random_uuid();
  k text := 'lu_bill_' || encode(extensions.gen_random_bytes(24), 'hex');
  r text[] := '{}'; j jsonb; a text; b text; d text; ok boolean; n int; org uuid;
BEGIN
  INSERT INTO auth.users (id, email, aud, role, email_confirmed_at) VALUES
    (u_a, 'link-a@example.invalid', 'authenticated', 'authenticated', now()),
    (u_b, 'link-b@example.invalid', 'authenticated', 'authenticated', now()),
    (u_v, 'link-v@example.invalid', 'authenticated', 'authenticated', now());
  UPDATE private.billing_webhook_keys SET revoked_at = now() WHERE revoked_at IS NULL;
  INSERT INTO private.billing_webhook_keys (key_hash, key_hint) VALUES (encode(extensions.digest(k, 'sha256'), 'hex'), right(k, 4));

  SELECT count(*) INTO n FROM public.websites WHERE site_type IS DISTINCT FROM 'connected' AND primary_domain IS NOT NULL AND domain_verified_at IS NULL;
  r := r || (CASE WHEN n = 0 THEN 'PASS' ELSE 'FAIL' END || ' staff sites stay trusted');

  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_a, 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  FOREACH d IN ARRAY ARRAY['youtube.com', 'https://www.youtube.com/@me', 'm.tiktok.com', 'instagram.com/me', 'sites.google.com', 'google.co.uk', 'x.com', 'amazon.fr', 'wixsite.com', 'github.io'] LOOP
    BEGIN PERFORM public.connect_my_site('Fake', d); r := r || ('FAIL accepted ' || d);
    EXCEPTION WHEN SQLSTATE '22023' THEN r := r || (CASE WHEN SQLERRM = 'domain_not_yours' THEN 'PASS' ELSE 'FAIL ' || SQLERRM END || ' refuses ' || d); END;
  END LOOP;

  j := public.connect_my_site('Site A', 'https://www.Link-Test-One.com/contact?x'); a := j->>'website_id'; org := (j->>'organization_id')::uuid;
  r := r || (CASE WHEN j->>'domain' = 'link-test-one.com' THEN 'PASS' ELSE 'FAIL' END || ' address cleaned');
  r := r || (CASE WHEN NOT private.is_website_live(a) AND public.get_public_website(a) IS NULL AND public.get_site_bundle(a) IS NULL THEN 'PASS' ELSE 'FAIL' END || ' not live before the proof');
  PERFORM set_config('request.headers', '{"origin":"https://link-test-one.com"}', true);
  r := r || (CASE WHEN NOT public.tag_ping(a) THEN 'PASS' ELSE 'FAIL' END || ' a forged visit proves nothing');
  PERFORM set_config('request.headers', '{}', true);
  BEGIN UPDATE public.websites SET domain_verified_at = now() WHERE id = a; r := r || 'FAIL owner proved it by hand'::text;
  EXCEPTION WHEN insufficient_privilege THEN r := r || 'PASS owner cannot write the proof'::text; END;
  BEGIN PERFORM public.site_link_verified('lu_bill_' || repeat('0', 48), a, 'link-test-one.com', 'tag'); r := r || 'FAIL wrong key'::text;
  EXCEPTION WHEN SQLSTATE 'PT401' THEN r := r || 'PASS server key required'::text; END;
  j := public.site_link_check_begin(a);
  r := r || (CASE WHEN (j->>'verified')::boolean = false AND j->>'domain' = 'link-test-one.com' THEN 'PASS' ELSE 'FAIL' END || ' owner may ask for a check');
  EXECUTE 'RESET ROLE';

  -- B types the same address: not reserved by A, and B proves it first.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_b, 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  j := public.connect_my_site('Site B', 'link-test-one.com'); b := j->>'website_id';
  r := r || (CASE WHEN b <> a AND (j->>'created')::boolean THEN 'PASS' ELSE 'FAIL' END || ' unproven address does not block the real owner');
  BEGIN PERFORM public.change_my_site_link(a, 'link-test-two.com'); r := r || 'FAIL B changed A'::text;
  EXCEPTION WHEN SQLSTATE 'PT403' THEN r := r || 'PASS B cannot change the site of A'::text; END;
  BEGIN PERFORM public.site_link_check_begin(a); r := r || 'FAIL B checked A'::text;
  EXCEPTION WHEN SQLSTATE 'PT403' THEN r := r || 'PASS B cannot check the site of A'::text; END;
  EXECUTE 'RESET ROLE';

  PERFORM set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  EXECUTE 'SET LOCAL ROLE anon';
  BEGIN PERFORM public.change_my_site_link(a, 'link-test-two.com'); r := r || 'FAIL anon changed'::text;
  EXCEPTION WHEN insufficient_privilege THEN r := r || 'PASS signed-out cannot change'::text; END;
  r := r || (CASE WHEN NOT public.site_link_verified(k, b, 'other.com', 'tag') THEN 'PASS' ELSE 'FAIL' END || ' proof of another address ignored');
  ok := public.site_link_verified(k, b, 'link-test-one.com', 'tag');
  r := r || (CASE WHEN ok AND public.get_public_website(b) IS NOT NULL THEN 'PASS' ELSE 'FAIL' END || ' live after the proof');
  PERFORM set_config('request.headers', '{"origin":"https://www.link-test-one.com"}', true);
  r := r || (CASE WHEN public.tag_ping(b) THEN 'PASS' ELSE 'FAIL' END || ' visits counted after the proof');
  PERFORM set_config('request.headers', '{}', true);
  BEGIN PERFORM public.site_link_verified(k, a, 'link-test-one.com', 'tag'); r := r || 'FAIL two proven'::text;
  EXCEPTION WHEN SQLSTATE 'PT409' THEN r := r || 'PASS one proven site per address'::text; END;
  EXECUTE 'RESET ROLE';

  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_b, 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN PERFORM public.change_my_site_link(b, 'youtube.com'); r := r || 'FAIL changed to youtube'::text;
  EXCEPTION WHEN SQLSTATE '22023' THEN r := r || 'PASS change refuses platforms'::text; END;
  j := public.change_my_site_link(b, 'link-test-one.com');
  r := r || (CASE WHEN NOT (j->>'changed')::boolean AND private.is_website_live(b) THEN 'PASS' ELSE 'FAIL' END || ' same address keeps the proof');
  j := public.change_my_site_link(b, 'https://link-test-three.com');
  EXECUTE 'RESET ROLE';
  SELECT w.domain_verified_at IS NULL AND w.tag_last_seen_at IS NULL AND w.allowed_origins = ARRAY['https://link-test-three.com','https://www.link-test-three.com'] INTO ok FROM public.websites w WHERE w.id = b;
  r := r || (CASE WHEN ok AND NOT private.is_website_live(b) THEN 'PASS' ELSE 'FAIL' END || ' change stops the old address and asks for a new proof');

  INSERT INTO public.organization_members (organization_id, user_id, role) VALUES (org, u_v, 'editor');
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_v, 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN PERFORM public.change_my_site_link(a, 'link-test-four.com'); r := r || 'FAIL editor changed'::text;
  EXCEPTION WHEN SQLSTATE 'PT403' THEN r := r || 'PASS editor cannot change the address'::text; END;
  EXECUTE 'RESET ROLE';

  UPDATE public.websites SET site_type = 'salon' WHERE id = a;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_a, 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN PERFORM public.change_my_site_link(a, 'link-test-four.com'); r := r || 'FAIL managed site changed'::text;
  EXCEPTION WHEN SQLSTATE 'PT403' THEN r := r || 'PASS sites managed by LevelUp stay put'::text; END;
  EXECUTE 'RESET ROLE';

  RAISE EXCEPTION E'SITE LINK TESTS (rolled back): % failed\n%', (SELECT count(*) FROM unnest(r) x WHERE x LIKE 'FAIL%'), array_to_string(r, E'\n');
END $$;
