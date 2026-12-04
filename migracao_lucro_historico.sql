-- ELA | Histórico persistente dos resultados mensais
-- Executar uma vez no Supabase SQL Editor.
-- Não altera nem apaga registos existentes.

CREATE TABLE IF NOT EXISTS public.ela_resumos_mensais (
  mes_referencia date PRIMARY KEY,
  faturacao numeric(12,2) NOT NULL DEFAULT 0,
  despesas_variaveis numeric(12,2) NOT NULL DEFAULT 0,
  custos_fixos numeric(12,2) NOT NULL DEFAULT 0,
  lucro_liquido numeric(12,2) NOT NULL DEFAULT 0,
  percentagem_lucro numeric(8,3) NOT NULL DEFAULT 0,
  atelier_75 numeric(12,2) NOT NULL DEFAULT 0,
  eva_15 numeric(12,2) NOT NULL DEFAULT 0,
  weza_10 numeric(12,2) NOT NULL DEFAULT 0,
  guardado_em timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT ela_resumos_mes_inicio CHECK (EXTRACT(DAY FROM mes_referencia) = 1)
);

CREATE INDEX IF NOT EXISTS idx_ela_resumos_mensais_data
  ON public.ela_resumos_mensais (mes_referencia DESC);

ALTER TABLE public.ela_resumos_mensais DISABLE ROW LEVEL SECURITY;

-- Verificação
SELECT mes_referencia, faturacao, despesas_variaveis, custos_fixos, lucro_liquido
FROM public.ela_resumos_mensais
ORDER BY mes_referencia DESC;
