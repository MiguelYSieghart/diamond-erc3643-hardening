#!/bin/bash
# @author VJR <vjr.joseroberto@gmail.com>
# Demonstracao do ataque de reentrancia numa Anvil local.
#   bash attack-demo.sh                  -> ERC1155Facet CORRIGIDO: ataque BLOQUEADO
#   VULNERABLE=true bash attack-demo.sh  -> ERC1155Facet ORIGINAL (46438ae): ataque FUNCIONA
# O script/ReentrancyAttack.s.sol faz o deploy do proprio Diamond, registra um ativo,
# emite 1000 tokens para Alice e executa o ataque com o DrainingReceiver.
set -e

ANVIL_PID=""
cleanup() { [ -n "$ANVIL_PID" ] && kill $ANVIL_PID 2>/dev/null; }
trap cleanup EXIT

echo "=== Iniciando Anvil ==="
anvil > /dev/null 2>&1 &
ANVIL_PID=$!
sleep 2

RPC="http://localhost:8545"
# Chave da conta 0 PADRAO da Anvil (publica, so existe na rede local de testes)
PK="0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"

echo ""
echo "=== Executando o ataque (VULNERABLE=${VULNERABLE:-false}) ==="
forge script script/ReentrancyAttack.s.sol \
  --tc ReentrancyAttack \
  --rpc-url $RPC \
  --private-key $PK \
  --broadcast --slow -v 2>&1 | grep -E "(SALDOS|>>>|!!!|Alice|Atacante|Drainer|ERC1155Facet:|Error)"

echo ""
echo "=== Demonstracao concluida! ==="
