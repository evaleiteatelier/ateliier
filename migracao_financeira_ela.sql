-- ELA | Ajuste de compatibilidade para a migração já executada
-- Executar uma única vez no Supabase SQL Editor.
-- Não apaga registos. Adapta as duas tabelas existentes ao código do site.
BEGIN;

-- Tecidos: manter o período já criado e acrescentar os campos usados pela interface.
ALTER TABLE public.tecidos_mensalidades
  ADD COLUMN IF NOT EXISTS mes_referencia date,
  ADD COLUMN IF NOT EXISTS dono_id uuid REFERENCES public.tecidos_donos(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS nome_dono text,
  ADD COLUMN IF NOT EXISTS posicao text,
  ADD COLUMN IF NOT EXISTS metodo_pagamento text,
  ADD COLUMN IF NOT EXISTS movimento_id uuid,
  ADD COLUMN IF NOT EXISTS nota text,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

UPDATE public.tecidos_mensalidades
SET mes_referencia = COALESCE(mes_referencia, date_trunc('month', periodo)::date)
WHERE mes_referencia IS NULL;

UPDATE public.tecidos_mensalidades tm
SET dono_id = ta.dono_id,
    nome_dono = COALESCE(tm.nome_dono, ta.nome_dono),
    posicao = COALESCE(tm.posicao, ta.posicao)
FROM public.tecidos_aluguer ta
WHERE ta.id = tm.aluguer_id;

ALTER TABLE public.tecidos_mensalidades
  ALTER COLUMN mes_referencia SET NOT NULL,
  ALTER COLUMN nome_dono SET DEFAULT 'Sem identificação';

CREATE UNIQUE INDEX IF NOT EXISTS ux_tecidos_mensalidade_mes_site
  ON public.tecidos_mensalidades(aluguer_id, mes_referencia);
CREATE INDEX IF NOT EXISTS idx_tecidos_mensalidades_estado_vencimento
  ON public.tecidos_mensalidades(estado, data_vencimento);

-- Movimentos: acrescentar os campos esperados pelo site sem eliminar os originais.
ALTER TABLE public.ela_movimentos_financeiros
  ADD COLUMN IF NOT EXISTS data_movimento date,
  ADD COLUMN IF NOT EXISTS metodo_pagamento text,
  ADD COLUMN IF NOT EXISTS pedido_id uuid REFERENCES public.pedidos(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS mensalidade_id uuid REFERENCES public.tecidos_mensalidades(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS capital numeric(12,2),
  ADD COLUMN IF NOT EXISTS juros numeric(12,2),
  ADD COLUMN IF NOT EXISTS origem text NOT NULL DEFAULT 'manual',
  ADD COLUMN IF NOT EXISTS referencia_externa text,
  ADD COLUMN IF NOT EXISTS criado_em timestamptz NOT NULL DEFAULT now();

ALTER TABLE public.ela_movimentos_financeiros
  ALTER COLUMN data SET DEFAULT CURRENT_DATE,
  ALTER COLUMN fluxo SET DEFAULT 'ENTRADA',
  ALTER COLUMN afeta_resultado SET DEFAULT true;

UPDATE public.ela_movimentos_financeiros
SET data_movimento = COALESCE(data_movimento, data)
WHERE data_movimento IS NULL;

-- O primeiro esquema criou uma restrição de tipo diferente. Remover apenas
-- CHECKs da coluna tipo para permitir as categorias usadas pela aplicação.
DO $$ DECLARE c record; BEGIN
  FOR c IN
    SELECT conname FROM pg_constraint
    WHERE conrelid = 'public.ela_movimentos_financeiros'::regclass
      AND contype = 'c'
      AND pg_get_constraintdef(oid) ILIKE '%tipo%'
  LOOP
    EXECUTE format('ALTER TABLE public.ela_movimentos_financeiros DROP CONSTRAINT %I', c.conname);
  END LOOP;
END $$;

ALTER TABLE public.ela_movimentos_financeiros
  ADD CONSTRAINT ela_movimentos_tipo_site_check
  CHECK (tipo IN (
    'recebimento_costura','recebimento_panos','recuperacao_capital',
    'juros','outro_ganho','pagamento','venda_reconhecida',
    'recebimento_encomenda','juros_divida','mensalidade_tecidos',
    'despesa','legado_nao_classificado'
  ));

-- Permitir que a interface identifique mensalidades pagas por um movimento.
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'tecidos_mensalidade_movimento_fk'
  ) THEN
    ALTER TABLE public.tecidos_mensalidades
      ADD CONSTRAINT tecidos_mensalidade_movimento_fk
      FOREIGN KEY (movimento_id)
      REFERENCES public.ela_movimentos_financeiros(id) ON DELETE SET NULL;
  END IF;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS ux_tecidos_mensalidade_movimento
  ON public.tecidos_mensalidades(movimento_id)
  WHERE movimento_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.ela_vendas_reconhecidas (
  pedido_id uuid PRIMARY KEY REFERENCES public.pedidos(id) ON DELETE CASCADE,
  valor_total numeric(12,2) NOT NULL CHECK (valor_total >= 0),
  data_reconhecimento date NOT NULL,
  movimento_inicial_id uuid REFERENCES public.ela_movimentos_financeiros(id) ON DELETE SET NULL,
  criado_em timestamptz NOT NULL DEFAULT now()
);

COMMIT;

-- Verificação
SELECT 'ela_movimentos_financeiros' AS tabela, count(*) AS registos FROM public.ela_movimentos_financeiros
UNION ALL
SELECT 'tecidos_mensalidades', count(*) FROM public.tecidos_mensalidades;
