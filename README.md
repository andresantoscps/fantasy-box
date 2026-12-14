# Rapina Fantasy Box

Fantasy de CrossFit / Hyrox no estilo Cartola. Primeiro evento: **Murph**. Logo de teste: Rapina CT.

- **App:** página única (`index.html`) publicada no GitHub Pages, visual de app mobile.
- **Banco e login:** Supabase (projeto `fantasy-box`, região São Paulo) com e-mail e senha.
- **Plano:** 7 dias grátis, depois R$ 4,99/mês por atleta. Rankings são abertos a todos (sem login).

## O que tem
- Conta do atleta dentro do seu CT (ou cria um CT novo no cadastro; pode trocar no perfil).
- Rankings por atleta, por CT, **por exercício** (parciais do Murph: corrida 1, pull-ups, push-ups, squats, corrida 2) e da temporada, com busca por nome e filtros de divisão, sexo, faixa etária, CT e colete.
- Fantasy: escale 5 atletas de qualquer CT (máx. 3 do mesmo), capitão pontua 2×, liga geral e liga do seu CT.
- Metas (peso, treino, competição, PR) com barra de progresso; meta batida = +20 pts.
- Desafios com validação do coach; envio de resultado pelo aluno (entra como pendente).
- Admin: lançar resultado com parciais, importação em lote (CSV com `;`), validar pendências, eventos (presets Murph e Hyrox), atletas, CTs, assinaturas (ativar +1/+12 meses, MRR), desafios e configurações (PIX, link de pagamento, WhatsApp).

## Pontuação
O mais rápido de cada categoria (divisão + sexo) faz 1000 pts; os demais, 1000 × melhor tempo ÷ seu tempo. Divisões abaixo da principal (Scaled, Open) valem 80%. CT = soma dos 5 melhores.

## Admin
O **primeiro usuário cadastrado vira admin**. Outros admins são adicionados em Admin → Assinaturas.

## Banco
Migrações em `supabase/migrations` (001 tabelas, 002 funções/RLS, 003 views de ranking, 004 dados iniciais + atletas demo). Os atletas demo podem ser apagados em Admin → Atletas.
