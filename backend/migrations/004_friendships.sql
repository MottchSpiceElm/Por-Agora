-- Identifica cada vínculo mesmo quando o mesmo par refaz um pedido.
ALTER TABLE friendships ADD COLUMN seq bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY;
CREATE INDEX friendships_inbox ON friendships(recipient, accepted, seq DESC);
CREATE INDEX friendships_outbox ON friendships(requester, accepted, seq DESC);
