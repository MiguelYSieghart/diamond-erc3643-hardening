// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

// Usado apenas por gas/gas-claims.sh, que copia este arquivo para test/ de uma
// copia temporaria do projeto (versao original e versao corrigida). Mede o gas de
// EXECUCAO do deploy de cada facet alterado (gasleft() antes e depois do `new`),
// sem o custo intrinseco da transacao (21000 + calldata do initcode).

import {Test, console} from "forge-std/Test.sol";
import {DiamondCutFacet} from "../src/facets/core/DiamondCutFacet.sol";
import {ERC1155Facet} from "../src/facets/token/ERC1155Facet.sol";
import {SupplyFacet} from "../src/facets/token/SupplyFacet.sol";

contract DeployCostProbe is Test {
    function test_DeployCost() public {
        uint256 g = gasleft();
        new DiamondCutFacet();
        console.log("DEPLOY_EXEC DiamondCutFacet", g - gasleft());
        g = gasleft();
        new ERC1155Facet();
        console.log("DEPLOY_EXEC ERC1155Facet", g - gasleft());
        g = gasleft();
        new SupplyFacet();
        console.log("DEPLOY_EXEC SupplyFacet", g - gasleft());
    }
}
