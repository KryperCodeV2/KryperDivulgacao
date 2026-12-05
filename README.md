# Kryper Live Studio

Aplicativo privado para organizar lives, comunidades e convites rastreáveis do canal KryperCode.

## Estado desta primeira entrega

- Interface responsiva em português brasileiro.
- Login administrativo via Supabase Auth (sem cadastro público de administradores).
- Cadastro de lives, publicação de página pública, cadastro de comunidades e registro de autorização.
- Links rastreáveis por comunidade, com registro de cliques e abertura da página pública.
- Modelagem inicial com RLS e funções públicas restritas em `supabase/migrations/0001_core.sql`.

## Configuração necessária

1. Crie um arquivo `.env` a partir de `.env.example` e informe `VITE_SUPABASE_URL` e `VITE_SUPABASE_ANON_KEY` do projeto Supabase.
2. Execute a migração SQL no projeto Supabase `chuyiljmegfqzosfuuxd` usando o SQL Editor ou o fluxo de migrations do Supabase CLI.
3. Crie o primeiro administrador pelo Supabase Auth Dashboard. O app não oferece cadastro público.
4. Configure as mesmas variáveis no ambiente de hospedagem.
5. Instale dependências com `npm install` e rode `npm run dev`; execute `npm run build` antes de publicar.

O ID do projeto, sozinho, não fornece a chave pública anon. Não coloque `service_role` ou outros segredos no frontend. O envio de vídeo ao vivo é feito pelo OBS/serviço escolhido; este painel apenas administra a campanha.

## Limitações explícitas

A busca automática de comunidades, publicação direta em redes, bot Telegram, IA, sincronização de métricas e exportação CSV não estão habilitados nesta primeira entrega. Nenhuma conexão externa é apresentada como conectada sem configuração real. A página pública mostra apenas campanhas publicadas. Aplicar a migração e configurar as variáveis é necessário para persistência real.
