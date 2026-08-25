"""Run SQL queries against the Olist database (olist.duckdb).

Usage:
    python run.py queries/analysis.sql        # run a file
    python run.py "SELECT COUNT(*) FROM pedidos"   # run a single query

Every query in the file must end with a semicolon. They run in order and each
result is printed separately.
"""

from __future__ import annotations

import sys
from pathlib import Path

import duckdb

BANCO = Path(__file__).parent / "olist.duckdb"
LIMITE_DE_LINHAS = 40


def _preparar_saida() -> None:
    """Force UTF-8 on stdout.

    O console do Windows usa cp1252 por padrao e nao consegue imprimir os
    caracteres de moldura que o DuckDB usa para desenhar tabelas.
    """
    sys.stdout.reconfigure(encoding="utf-8")


def _so_comentario(consulta: str) -> bool:
    """Whether the chunk holds no SQL at all -- only comment lines.

    Acontece no fim de todo arquivo que termina com um comentario: o texto
    depois do ultimo ponto e virgula vira um trecho sem comando. O DuckDB
    aceita, nao devolve resultado (None), e o .show() quebraria.
    """
    linhas = [ln.strip() for ln in consulta.splitlines() if ln.strip()]
    return all(ln.startswith("--") for ln in linhas)


def _cortar_em_pontos_e_virgula(texto: str) -> list[str]:
    """Split the script on ';' -- but only where it really separates commands.

    Um split(';') cru tambem corta o ';' que aparece DENTRO de um comentario
    ou de um texto entre aspas, e o pedaco solto vira uma consulta invalida.
    Aqui o texto e percorrido guardando dois estados: se estamos depois de um
    '--' (ate o fim da linha) e se estamos dentro de aspas simples.
    """
    trechos: list[str] = []
    atual: list[str] = []
    em_comentario = False
    em_texto = False

    for i, char in enumerate(texto):
        if em_comentario:
            if char == "\n":
                em_comentario = False
        elif em_texto:
            if char == "'":
                em_texto = False
        elif char == "'":
            em_texto = True
        elif char == "-" and texto[i + 1 : i + 2] == "-":
            em_comentario = True
        elif char == ";":
            trechos.append("".join(atual))
            atual = []
            continue
        atual.append(char)

    trechos.append("".join(atual))
    return trechos


def separar_consultas(texto: str) -> list[str]:
    """Split a script into individual queries, skipping the empty ones."""
    trechos = [c.strip() for c in _cortar_em_pontos_e_virgula(texto) if c.strip()]
    return [c for c in trechos if not _so_comentario(c)]


def _e_explain(consulta: str) -> bool:
    """Whether the command is an EXPLAIN, ignoring leading comments."""
    for linha in consulta.splitlines():
        limpa = linha.strip()
        if not limpa or limpa.startswith("--"):
            continue
        return limpa.upper().startswith("EXPLAIN")
    return False


def executar(consultas: list[str]) -> None:
    with duckdb.connect(str(BANCO), read_only=True) as con:
        for i, consulta in enumerate(consultas, start=1):
            print(f"\n--- query {i} " + "-" * 50)
            print(consulta)
            print()
            try:
                resultado = con.sql(consulta)
                if _e_explain(consulta):
                    # The plan arrives as one string with newlines inside.
                    # Drawn into a table cell it is unreadable.
                    for linha in resultado.fetchall():
                        print(linha[-1])
                else:
                    resultado.show(max_rows=LIMITE_DE_LINHAS)
            except duckdb.Error as erro:
                print(f"ERROR: {erro}")


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 1

    _preparar_saida()
    argumento = sys.argv[1]
    caminho = Path(argumento)

    if caminho.suffix == ".sql":
        if not caminho.exists():
            print(f"File not found: {caminho}")
            return 1
        consultas = separar_consultas(caminho.read_text(encoding="utf-8"))
    else:
        consultas = separar_consultas(argumento)

    if not consultas:
        print("No query found.")
        return 1

    executar(consultas)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
