CREATE TABLE users (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 handle text UNIQUE NOT NULL CHECK(handle ~ '^[a-z0-9_]{3,24}$'),
 password_hash text NOT NULL
);
CREATE TABLE friendships (
 requester uuid REFERENCES users ON DELETE CASCADE NOT NULL,
 recipient uuid REFERENCES users ON DELETE CASCADE NOT NULL,
 accepted boolean NOT NULL DEFAULT false,
 CHECK(requester <> recipient)
);
CREATE UNIQUE INDEX one_pair ON friendships(least(requester,recipient), greatest(requester,recipient));
CREATE TABLE follows (
 follower uuid REFERENCES users ON DELETE CASCADE,
 target uuid REFERENCES users ON DELETE CASCADE,
 PRIMARY KEY(follower,target), CHECK(follower <> target)
);
CREATE TABLE blocks (
 blocker uuid REFERENCES users ON DELETE CASCADE,
 target uuid REFERENCES users ON DELETE CASCADE,
 PRIMARY KEY(blocker,target), CHECK(blocker <> target)
);
-- O id do arquivo corresponde ao UUID da primeira troca, mesmo após sua exclusão.
CREATE TABLE pfp_assets (
 id uuid PRIMARY KEY,
 owner uuid NOT NULL REFERENCES users ON DELETE CASCADE,
 UNIQUE(owner,id)
);
CREATE TABLE pfp_swaps (
 id uuid PRIMARY KEY,
 seq bigint GENERATED ALWAYS AS IDENTITY UNIQUE,
 owner uuid NOT NULL REFERENCES users ON DELETE CASCADE,
 asset uuid NOT NULL,
 FOREIGN KEY(owner,asset) REFERENCES pfp_assets(owner,id),
 previous uuid REFERENCES pfp_swaps ON DELETE SET NULL,
 caption varchar(280) NOT NULL DEFAULT '',
 visibility text NOT NULL CHECK(visibility IN ('public','friends','private')),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX history ON pfp_swaps(owner,seq DESC);
CREATE INDEX references_asset ON pfp_swaps(asset);
CREATE INDEX references_previous ON pfp_swaps(previous);
CREATE FUNCTION blocked(a uuid,b uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT EXISTS(SELECT FROM blocks WHERE (blocker,target) IN ((a,b),(b,a)))
$$;
CREATE FUNCTION friends(a uuid,b uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT EXISTS(SELECT FROM friendships WHERE accepted AND
 least(requester,recipient)=least(a,b) AND greatest(requester,recipient)=greatest(a,b))
$$;
CREATE FUNCTION visible_to(viewer uuid,author uuid,v text) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT NOT blocked(viewer,author) AND
 (viewer=author OR v='public' OR (v='friends' AND friends(viewer,author)))
$$;
