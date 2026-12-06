-- 1. Enable pgvector extension
CREATE EXTENSION IF NOT EXISTS vector;

-- 2. Create documents table for RAG chunks
CREATE TABLE IF NOT EXISTS documents (
  id bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  content text NOT NULL,
  embedding vector(1536), -- Standard size for OpenAI text-embedding-3-small
  metadata jsonb DEFAULT '{}'::jsonb,
  created_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 3. Create chat_sessions table to track conversations
CREATE TABLE IF NOT EXISTS chat_sessions (
  id text PRIMARY KEY, -- Session ID generated on the frontend client
  created_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL,
  metadata jsonb DEFAULT '{}'::jsonb
);

-- 4. Create chat_messages table to store chat history
CREATE TABLE IF NOT EXISTS chat_messages (
  id bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  session_id text NOT NULL REFERENCES chat_sessions(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('user', 'assistant')),
  content text NOT NULL,
  created_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 5. Create match_documents function for similarity search
CREATE OR REPLACE FUNCTION match_documents (
  query_embedding vector(1536),
  match_threshold float,
  match_count int
) RETURNS TABLE (
  id bigint,
  content text,
  metadata jsonb,
  similarity float
)
LANGUAGE plpgsql STABLE
AS $$
BEGIN
  RETURN QUERY
  SELECT
    documents.id,
    documents.content,
    documents.metadata,
    1 - (documents.embedding <=> query_embedding) AS similarity
  FROM documents
  WHERE 1 - (documents.embedding <=> query_embedding) > match_threshold
  ORDER BY documents.embedding <=> query_embedding
  LIMIT match_count;
END;
$$;

-- 6. Create Indexes
-- HNSW index for fast vector cosine similarity search
CREATE INDEX IF NOT EXISTS documents_embedding_hnsw_idx 
ON documents USING hnsw (embedding vector_cosine_ops);

-- Index for retrieving rolling memory window (last 20 messages per session)
CREATE INDEX IF NOT EXISTS chat_messages_session_created_idx 
ON chat_messages (session_id, created_at DESC);

-- 7. Row Level Security (RLS) Policies
ALTER TABLE documents ENABLE ROW LEVEL SECURITY;
ALTER TABLE chat_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE chat_messages ENABLE ROW LEVEL SECURITY;

-- documents policies: Allow anonymous read-only access for RAG queries; write access to admin/service role
CREATE POLICY "Allow public read access to documents" ON documents
  FOR SELECT USING (true);

-- chat_sessions policies: Restrict direct client access. Access is fully brokered by n8n (using service role).
-- If direct frontend CRUD is required, we will add specific policies later.
CREATE POLICY "Allow service_role full access to chat_sessions" ON chat_sessions
  FOR ALL TO service_role USING (true);

-- chat_messages policies: Restrict direct client access. Access is fully brokered by n8n (using service role).
CREATE POLICY "Allow service_role full access to chat_messages" ON chat_messages
  FOR ALL TO service_role USING (true);
