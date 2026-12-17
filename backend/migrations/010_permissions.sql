-- O filtro vale também para a miniatura anterior e o acesso direto à mídia.
CREATE OR REPLACE FUNCTION visible_to(viewer uuid,author uuid,v text)
RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT EXISTS(SELECT FROM users WHERE id=author AND is_active)
 AND NOT blocked(viewer,author)
 AND (viewer=author OR v='public' OR (v='friends' AND friends(viewer,author)))
$$;

DELETE FROM sessions s USING users u WHERE s.user_id=u.id AND NOT u.is_active;
CREATE FUNCTION revoke_inactive_sessions() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 DELETE FROM sessions WHERE user_id=NEW.id;
 RETURN NEW;
END;
$$;
CREATE TRIGGER revoke_on_deactivation AFTER UPDATE OF is_active ON users
FOR EACH ROW WHEN (OLD.is_active AND NOT NEW.is_active)
EXECUTE FUNCTION revoke_inactive_sessions();

UPDATE registration_policy SET mode='closed' WHERE singleton;
