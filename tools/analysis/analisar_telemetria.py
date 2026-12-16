"""Análise da telemetria do SingulArity.

Lê todos os CSVs de uma pasta (gerados pelo jogo ou pelo tools/simulate.gd),
junta num único DataFrame e mostra um resumo por partida.

Uso:
    pip install -r tools/analysis/requirements.txt
    python tools/analysis/analisar_telemetria.py telemetry_out
    python tools/analysis/analisar_telemetria.py ~/.local/share/godot/app_userdata/SingulArity/telemetry

Para SQL, o DuckDB lê a mesma pasta sem carregar nada antes:
    SELECT seed, min(cash) AS pior_caixa
    FROM read_csv_auto('telemetry_out/*.csv')
    GROUP BY seed ORDER BY pior_caixa;
"""

from __future__ import annotations

import sys
from pathlib import Path

import pandas as pd


def carregar(pasta: Path) -> pd.DataFrame:
    # Uma partida encerrada antes do primeiro mês fechar deixa um CSV vazio.
    arquivos = [a for a in sorted(pasta.glob("*.csv")) if a.stat().st_size > 0]
    if not arquivos:
        raise SystemExit(f"Nenhum CSV com dados em {pasta}")
    df = pd.concat((pd.read_csv(a) for a in arquivos), ignore_index=True)
    df["month"] = pd.to_datetime(df["month"], format="%Y-%m")
    return df


def resumo_por_partida(df: pd.DataFrame) -> pd.DataFrame:
    # Primeiro mês em que o caixa ficou negativo (NaT se nunca ficou).
    negativo = df[df["cash"] < 0].groupby("run_id")["month"].min().rename("primeiro_mes_negativo")
    cols = {
        "meses": ("month_index", "count"),
        "caixa_fim_mes_1": ("cash", "first"),
        "caixa_final": ("cash", "last"),
        "pior_caixa": ("cash", "min"),
        "market_share_final": ("market_share", "last"),
    }
    # Colunas da Fase 1 (CSVs da Fase 0 não têm).
    extras = {
        "receita_total": ("revenue", "sum"),
        "share_max": ("market_share", "max"),
        "melhor_capacidade": ("capability_score", "max"),
        "tecnicas": ("techs_researched", "last"),
        "faliu": ("game_over", "max"),
    }
    for nome, (col, fn) in extras.items():
        if col in df.columns:
            cols[nome] = (col, fn)
    agg = df.groupby(["run_id", "seed"]).agg(**cols)
    return agg.join(negativo, on="run_id")


def main() -> None:
    pasta = Path(sys.argv[1] if len(sys.argv) > 1 else "telemetry_out").expanduser()
    df = carregar(pasta)
    print(f"{df['run_id'].nunique()} partidas, {len(df)} meses no total\n")
    resumo = resumo_por_partida(df)
    print(resumo.to_string())
    if "faliu" in resumo.columns:
        print(f"\nFaliram: {int(resumo['faliu'].sum())} de {len(resumo)} partidas")


if __name__ == "__main__":
    main()
