#!/bin/sh
# Refaz todos os sons e o CREDITOS.txt.
# Uso: gerar_tudo.sh <pasta com os clipes <id>.wav> <json com licença, autor e título>
set -e
cd "$(dirname "$0")"
python3 gerar_efeitos.py "$1" "$2"
python3 gerar_cachorro.py "$1" "$2"
python3 gerar_musica.py "$1" "$2"
{
  cat creditos_base.txt
  for g in efeitos musica cachorro; do  # porcos: já estão no creditos_base.txt
    printf '\n[%s]\n' "$g"
    cat "creditos_$g.txt"
  done
} > ../../assets/audio/CREDITOS.txt
