#!/usr/bin/env bash
# Roda o benchmark do protótipo nos três renderers e em duas cargas.
# Uso: prototipos/mundo3d/bench_matriz.sh [caminho-do-godot] > resultado.txt
# Precisa de janela e de GPU real para os números de FPS valerem alguma coisa.
set -u
GODOT="${1:-godot}"
cd "$(dirname "$0")/../.."
for renderer in gl_compatibility mobile forward_plus; do
	for carga in "--avatars=50 --racks=500" "--avatars=200 --racks=2000"; do
		for modo in nodes multimesh; do
			for sombras in 1 0; do
				"$GODOT" -s prototipos/mundo3d/bench.gd --rendering-method "$renderer" -- $carga --mode=$modo --shadows=$sombras --seconds=5 2>&1 | grep '^BENCH'
			done
		done
	done
done
