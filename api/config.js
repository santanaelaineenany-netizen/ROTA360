// Função serverless da Vercel: entrega ao app a URL e a chave PÚBLICA do Supabase.
// Os valores vêm das variáveis de ambiente que a integração Supabase cria na Vercel
// (ou que você cadastra manualmente em Settings > Environment Variables).
// Nunca exponha aqui a SUPABASE_SERVICE_ROLE_KEY / secret key.
module.exports = (req, res) => {
  const env = process.env;
  const url = env.SUPABASE_URL || env.NEXT_PUBLIC_SUPABASE_URL || null;
  const key =
    env.SUPABASE_ANON_KEY ||
    env.NEXT_PUBLIC_SUPABASE_ANON_KEY ||
    env.SUPABASE_PUBLISHABLE_KEY ||
    env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ||
    null;
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.statusCode = 200;
  res.end(JSON.stringify({ url, key }));
};
