#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Reproduz os custos de gas das tres correcoes (artigo, Tabela 2), comparando o
# projeto ORIGINAL (commit 46438ae, antes do hardening) com a versao corrigida.
#
#   uso:  cd packages/contracts && make gas-claims      (ou bash gas/gas-claims.sh)
#
# Metodo (o mesmo nas duas versoes, mesmo forge/solc/foundry.toml):
#   1. safeTransferFrom (ERC1155FacetTest)  -> mediana do `forge test --gas-report`
#   2. deploy do DiamondCutFacet           -> gas de execucao do `new` (gasleft),
#                                              e tambem o "Deployment Cost" do gas-report
#   3. mint (SupplyFacetTest)              -> mediana do `forge test --gas-report`
# Requisitos: git (historico com o commit base), forge, bash, awk, tar.
# Saida completa: gas-claims-report.txt. Tempo: ~5-10 min (duas compilacoes via_ir).
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
BASE="${BASE:-46438ae}"
REPORT="${REPORT:-$ROOT/gas-claims-report.txt}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

command -v forge >/dev/null || { echo "forge nao encontrado (instale o Foundry v1.5.1)"; exit 1; }
REPO="$(git -C "$ROOT" rev-parse --show-toplevel)"
REL="$(git -C "$ROOT" rev-parse --show-prefix)"; REL="${REL%/}"
git -C "$REPO" cat-file -e "${BASE}^{commit}" 2>/dev/null || {
  echo "Commit base $BASE nao encontrado. Clone sem --depth ou rode: git fetch --unshallow"; exit 1; }

echo "forge: $(forge --version | head -1)"
echo "base (original): $BASE   corrigido: $(git -C "$REPO" rev-parse --short HEAD) (arvore de trabalho)"

prepare() { # $1 = destino, $2 = base|current
  mkdir -p "$1"
  if [ "$2" = base ]; then
    git -C "$REPO" archive "${BASE}:${REL}" | tar -x -C "$1"
  else
    cp -R src test script foundry.toml remappings.txt "$1"/
  fi
  rm -rf "$1/lib" "$1/out" "$1/cache"
  ln -s "$ROOT/lib" "$1/lib"                 # mesmos submodulos (iguais nos dois commits)
  cp "$ROOT/gas/DeployCostProbe.t.sol" "$1/test/DeployCostProbe.t.sol"
}

measure() { # $1 = diretorio, $2 = arquivo de saida
  # gas-report (transferencia e mint) e, separado, a sonda de deploy: com --gas-report
  # o forge isola cada chamada numa transacao propria, o que distorce o gasleft() do `new`.
  (cd "$1" && forge test --gas-report --match-contract 'ERC1155FacetTest|SupplyFacetTest' \
      && forge test --match-contract DeployCostProbe -vv) > "$2" 2>&1 \
    || { echo "forge test falhou em $1 (veja $2)"; tail -20 "$2"; exit 1; }
}

# coluna da tabela do gas-report: 3=Min 4=Avg 5=Median 6=Max
fn_gas() { # $1 arquivo, $2 contrato, $3 funcao, $4 coluna
  awk -F'|' -v c=":$2 Contract" -v f="$3" -v col="$4" '
    index($0,c){sec=1; next}
    sec && /Contract[ ]*\|/ {sec=0}
    sec { n=$2; gsub(/ /,"",n); if (n==f) { v=$col; gsub(/ /,"",v); print v; exit } }' "$1"
}
deploy_cost() { # $1 arquivo, $2 contrato  ("Deployment Cost" do gas-report)
  awk -F'|' -v c=":$2 Contract" '
    index($0,c){sec=1; next}
    sec && /Deployment Cost/ {want=1; next}
    sec && want && $2 ~ /[0-9]/ { v=$2; gsub(/ /,"",v); print v; exit }' "$1"
}
probe() { awk -v k="$2" '$0 ~ "DEPLOY_EXEC "k" " {print $NF; exit}' "$1"; }

prepare "$WORK/base" base
prepare "$WORK/current" current
echo "Medindo versao original (compilacao via_ir, alguns minutos)..."
measure "$WORK/base" "$WORK/base.txt"
echo "Medindo versao corrigida..."
measure "$WORK/current" "$WORK/current.txt"

B1=$(fn_gas "$WORK/base.txt" ERC1155Facet safeTransferFrom 5)
C1=$(fn_gas "$WORK/current.txt" ERC1155Facet safeTransferFrom 5)
B2=$(probe "$WORK/base.txt" DiamondCutFacet)
C2=$(probe "$WORK/current.txt" DiamondCutFacet)
B2T=$(deploy_cost "$WORK/base.txt" DiamondCutFacet)
C2T=$(deploy_cost "$WORK/current.txt" DiamondCutFacet)
B3=$(fn_gas "$WORK/base.txt" SupplyFacet mint 5)
C3=$(fn_gas "$WORK/current.txt" SupplyFacet mint 5)
for v in "$B1" "$C1" "$B2" "$C2" "$B2T" "$C2T" "$B3" "$C3"; do
  [ -n "$v" ] || { echo "Nao consegui extrair um valor do gas-report"; exit 1; }
done
D1=$((C1 - B1)); D2=$((C2 - B2)); D2T=$((C2T - B2T)); D3=$((C3 - B3))

fail=0
check() { if eval "$2"; then echo "  [PASS] $1"; else echo "  [FAIL] $1"; fail=1; fi; }
{
  echo
  echo "== Custos de gas das correcoes (original $BASE -> corrigido) =="
  printf '%-34s %12s %12s %10s %10s\n' "medida" "original" "corrigido" "diferenca" "artigo"
  printf '%-34s %12s %12s %+10d %10s\n' "1 safeTransferFrom (mediana)" "$B1" "$C1" "$D1" "+23872"
  printf '%-34s %12s %12s %+10d %10s\n' "2 deploy DiamondCutFacet (exec.)" "$B2" "$C2" "$D2" "+654942"
  printf '%-34s %12s %12s %+10d %10s\n' "  deploy DiamondCutFacet (tx)" "$B2T" "$C2T" "$D2T" "-"
  printf '%-34s %12s %12s %+10d %10s\n' "3 mint (mediana)" "$B3" "$C3" "$D3" "+173"
  echo
  check "Reivindicacao 1: ReentrancyGuard custa +23872 gas por transferencia (< 25000)" "[ $D1 -eq 23872 ]"
  check "Reivindicacao 2: timelock custa < 655000 gas no deploy (medido: +$D2)" "[ $D2 -gt 0 ] && [ $D2 -lt 655000 ]"
  check "Reivindicacao 3: RBAC por token custa +173 gas por mint" "[ $D3 -eq 173 ]"
  echo
  echo "Nota (2): o artigo reporta +654942, medido com uma versao do Foundry que nao foi"
  echo "registrada. Com forge $(forge --version | head -1 | awk '{print $3}') e solc 0.8.28, o gas de execucao do deploy"
  echo "da +$D2 ($((D2 - 654942)) em relacao ao artigo); a conclusao do artigo (< 655000) se mantem."
  echo "Contando a transacao inteira (21000 + calldata do initcode, 'Deployment Cost' do"
  echo "gas-report), o acrescimo e +$D2T, acima de 655000. Ver README, Reivindicacao #4."
  if [ $fail -eq 0 ]; then echo "GAS CLAIMS REPRODUCED"; else echo "GAS CLAIMS NOT REPRODUCED"; fi
} | tee "$REPORT"
cat "$WORK/base.txt" > "$REPORT.original.log"; cat "$WORK/current.txt" > "$REPORT.corrigido.log"
exit $fail
