# Diamond ERC-3643 — Contracts

> Security tests by VJR <vjr.joseroberto@gmail.com>

Solidity smart contracts for the Diamond ERC-3643 protocol. See the [root README](../../README.md) for full architecture documentation.

## Quick Start

```bash
forge install
make build       # forge build --sizes
make test        # all 476 tests
```

## Security Vulnerability Analysis & Fix Proofs

This repository includes targeted tests and deploy scripts that prove three
specific security vulnerabilities are correctly addressed:

| Item | Vulnerability | Test File(s) | Status |
|------|--------------|--------------|--------|
| 1.7  | Timeloss on `diamondCut` | `TimelockVulnerability.t.sol` | Fixed |
| 1.9  | Reentrancy via `safeTransferFrom` | `ReentrancyAttackProof.t.sol` / `ReentrancyAttack.s.sol` | Fixed |
| 2.3  | Over-permissive global roles | `RBAC_TokenScoped_Vulnerability.t.sol` / `VulnerabilityFixed.t.sol` | Fixed |

Run all vulnerability tests:

```bash
make test-contract CONTRACT=TimelockVulnerabilityTest
make test-contract CONTRACT=ReentrancyAttackProof
make test-contract CONTRACT=RBAC_TokenScopedTest
make test-contract CONTRACT=VulnerabilityFixedTest
```

---

## Item 1.7 — Timelock on `diamondCut`

**Vulnerability:** The Diamond owner can replace any facet in a single
transaction with no delay. An attacker who compromises the owner key (or a
malicious owner) can instantly swap `ERC1155Facet` for a no-op version,
draining or freezing all tokens.

**Fix:** A `TimelockDiamondCutFacet` that enforces a configurable delay:
- `diamondCut()` → reverts when `timelockDuration > 0`
- `proposeDiamondCut()` → queues a cut
- `executeDiamondCut()` → applies the cut after the delay

### Tests

All three tests **PASS** (expected).

| Test | What it does | Expected | Why |
|------|-------------|----------|-----|
| `test_DiamondCutWithoutTimelock_ExecutesImmediately` | Owner replaces `ERC1155Facet` with a malicious facet in 1 tx on a Diamond that has **no timelock** | **PASS** (swap succeeds) | This is the **vulnerable scenario** — without a timelock, the attack works instantly. The test proves the attack vector exists, confirming why the timelock is necessary. |
| `test_DiamondCutWithTimelock_BlocksDirectExecution` | Owner enables a 7-day timelock, then attempts a direct `diamondCut` | **PASS** (reverts) | `DirectCutBlockedByTimelock` is thrown. The timelock prevents instant facet swaps. |
| `test_DiamondCutWithTimelock_ProposeExecuteWorks` | Owner proposes a cut, waits 7 days, then executes it | **PASS** (swap succeeds) | The legitimate upgrade flow works correctly — propose, wait, execute. Also verifies a proposal cannot be executed twice. |

---

## Item 1.9 — Reentrancy on `safeTransferFrom`

**Vulnerability:** The ERC-1155 `safeTransferFrom` callback
(`onERC1155Received`) can re-enter the same function to drain the caller's
entire balance. Without `ReentrancyGuard`, a malicious receiver can call
`safeTransferFrom` again inside the callback before the first transfer
updates the balance.

**Fix:** `ERC1155Facet` uses `nonReentrant` (from OpenZeppelin's
`ReentrancyGuard`), which reverts any reentrant call.

### Files

| File | Purpose | Expected result |
|------|---------|----------------|
| `test/unit/ReentrancyAttackProof.t.sol` | Unit test proving the fix blocks reentrancy | **PASS** (attack reverts) |
| `script/ReentrancyAttack.s.sol` | Deploy script that reproduces the **vulnerable version** (no guard) for demonstration | Attack **succeeds** — Alice loses all tokens |
| `attack-demo.sh` | Shell script to run the vulnerable demo on a local Anvil fork | Shows the contrast: without guard → tokens drained |

### Unit Test — `test_Prove_ReentrancyGuard_BlocksAttack`

**Expected: PASS**

Steps:
1. Mint 1000 tokens to Alice
2. Deploy `DrainingReceiver` (a malicious contract that re-enters on receipt)
3. Alice calls `safeTransferFrom(alice, drainer, tokenId, 200, "")`
4. The outer transfer starts, calls `onERC1155Received` on the receiver
5. Inside the callback, `DrainingReceiver` calls `safeTransferFrom(alice, attacker, tokenId, remaining)` again
6. **ReentrancyGuard** detects the reentrancy and **reverts**
7. The outer transfer also reverts — Alice keeps all 1000 tokens

**Without the fix**, step 6 would succeed and the attacker would drain
Alice's entire balance in the same transaction.

### Vulnerable Demo — `ReentrancyAttack.s.sol`

This script deploys a Diamond and intentionally calls `safeTransferFrom`
**without** ReentrancyGuard protection. Alice intends to send 200 tokens to
the drainer, but the malicious `onERC1155Received` callback drains the
remaining 800 to the attacker.

Run it:

```bash
bash attack-demo.sh
```

Expected output shows Alice losing everything and the attacker profiting.

---

## Item 2.3 — Over-Permissive Global Roles (RBAC Token Scoping)

**Vulnerability:** A global `ISSUER_ROLE` allowed minting **any** token in the
system. An account with `ISSUER_ROLE` could mint token A, token B, and every
other registered token, even if they only needed access to one. This violates
the principle of least privilege.

**Fix:** The `_enforceIssuerOrOwner()` and `_enforceTransferAgentOrOwner()`
functions now check **both** the global role (`roles`) and a token-scoped
role (`tokenRoles`). A global role alone is no longer sufficient — the caller
must either:
- Be the Diamond owner, or
- Have the global role **OR** a token-scoped role for that specific `tokenId`

The token-scoped role functions (`grantTokenRole`, `revokeTokenRole`,
`hasTokenRole`, `hasRoleWithToken`) are already deployed as part of
`AccessControlFacet` (included in the standard `DiamondHelper` setup). No
additional facet deployment is needed.

### Files

| File | Purpose |
|------|---------|
| `test/unit/RBAC_TokenScoped_Vulnerability.t.sol` | Tests the **current production code** (with the fix active) |
| `test/unit/VulnerabilityFixed.t.sol` | Dedicated tests proving the **corrected behavior** works |

### `RBAC_TokenScoped_Vulnerability.t.sol` — Tests A, B, C

All three tests **PASS** (expected).

#### Test A — `test_GlobalRoles_OverPermissive`

**Expected: PASS**

| Step | Action | Expected |
|------|--------|----------|
| 1 | Alice receives `ISSUER_ROLE` globally | Role granted |
| 2 | Alice tries to mint token A (id=1) | **REVERT** — global role alone is no longer sufficient |
| 3 | Alice tries to mint token B (id=2) | **REVERT** |
| 4 | Assert: no tokens were minted | PASS |

> **Why this is correct:** In the **old** vulnerable code, both mint calls
> would succeed — that was the vulnerability. With the fix, a global role
> without a token-scoped role is rejected. The test expects `REVERT` because
> the fix correctly denies the old over-permissive behavior. The test passes
> precisely **because the vulnerability is fixed**.

#### Test B — `test_TokenScopedRoles_BlocksCrossToken`

**Expected: PASS**

| Step | Action | Expected |
|------|--------|----------|
| 1 | Replace `SupplyFacet` with `SupplyFacetMigrated` (checks both roles + tokenRoles) | Done via `diamondCut` |
| 2 | Revoke Alice's global `ISSUER_ROLE` | Role revoked |
| 3 | Grant Alice token-scoped `ISSUER_ROLE` only for `tokenId=1` | Scoped role granted |
| 4 | Alice mints token A (id=1) | **SUCCESS** — has scoped role for tokenId 1 |
| 5 | Alice mints token B (id=2) | **REVERT** — no scoped role for tokenId 2 |
| 6 | Assert: only token A was minted | PASS |

Proves that token-scoped roles correctly restrict minting to the specific
token the role was granted for.

#### Test C — `test_TokenScopedRoles_GlobalAndScopedCoexist`

**Expected: PASS**

| Step | Action | Expected |
|------|--------|----------|
| 1 | Replace `SupplyFacet` with `SupplyFacetMigrated` | Done via `diamondCut` |
| 2 | Grant Alice global `ISSUER_ROLE` | Role granted |
| 3 | Grant Bob token-scoped `ISSUER_ROLE` only for `tokenId=1` | Scoped role granted |
| 4 | Alice mints token A (id=1) | **SUCCESS** — via global role |
| 5 | Bob mints token A (id=1) | **SUCCESS** — via scoped role |
| 6 | Bob mints token B (id=2) | **REVERT** — scoped role only covers tokenId 1 |
| 7 | Alice mints token B (id=2) | **SUCCESS** — global role covers any tokenId |
| 8 | Assert: all balances correct | PASS |

Proves that global roles and token-scoped roles coexist correctly: a global
role still covers all tokens, while a scoped role is restricted to its
specific token.

### `VulnerabilityFixed.t.sol` — Corrected Behavior

All four tests **PASS** (expected). This file demonstrates the intended
final behavior without needing any facet swaps.

| Test | What it proves |
|------|----------------|
| `test_TokenScopedRole_GrantsPerTokenAccess` | Alice with scoped role for token 1 can mint token 1 but not token 2 |
| `test_GlobalRoleAlone_IsRejected` | Global `ISSUER_ROLE` alone is rejected — must have either scoped role or be owner |
| `test_OwnerCanStillMintAnyToken` | The Diamond owner (super-admin) can still mint any token |
| `test_TokenScopedTransferAgent` | Token-scoped `TRANSFER_AGENT` works the same way for `forcedTransfer` |

---

## Structure

```
src/
├── Diamond.sol                    # EIP-2535 proxy
├── facets/                        # 21 facets by domain
│   ├── core/                      # DiamondCut, Loupe, Ownership
│   ├── token/                     # ERC1155, Supply, Metadata, AssetManager
│   ├── security/                  # AccessControl, Pause, Emergency
│   ├── identity/                  # IdentityRegistry, ClaimTopics, TrustedIssuer
│   ├── compliance/                # ComplianceRouterFacet
│   ├── plugins/                   # GlobalPluginFacet
│   ├── routers/                   # PluginRouterFacet
│   └── rwa/                       # Freeze, Recovery, Snapshot, Dividend, AssetGroup
├── compliance/modules/            # Pluggable compliance modules (gating)
│   ├── CountryRestrictModule.sol
│   ├── MaxBalanceModule.sol
│   └── MaxHoldersModule.sol
├── plugins/modules/               # Pluggable plugin modules (reactive)
│   └── YieldDistributorModule.sol
├── interfaces/
│   ├── plugins/                   # IPluginModule, IHookablePlugin
│   └── ...
├── storage/                       # 12 namespaced storage libraries
├── libraries/                     # LibDiamond, LibAppStorage
└── initializers/                  # DiamondInit

test/
├── unit/                          # 1:1 with facets + modules
│   ├── GlobalPluginFacet.t.sol    # 30 tests
│   ├── modules/plugins/           # YieldDistributorModule tests (50 tests)
│   ├── TimelockVulnerability.t.sol
│   ├── ReentrancyAttackProof.t.sol
│   ├── RBAC_TokenScoped_Vulnerability.t.sol
│   └── VulnerabilityFixed.t.sol
├── fuzz/                          # Property-based fuzz tests
├── invariant/                     # FREI-PI invariant tests
├── echidna/                       # Echidna fuzzing
└── helpers/                       # DiamondHelper, MockERC20, MockPluginModule

script/
├── Deploy.s.sol                   # Full deploy (21 facets + Diamond + EIP-1967)
├── ReentrancyAttack.s.sol         # Vulnerable reentrancy demo script
└── ...

attack-demo.sh                     # One-command reentrancy attack demo on Anvil
```

## Commands

```bash
make build                    # forge build --sizes
make test                     # all 476 tests
make test-vvv                 # verbose
make test-fuzz                # fuzz tests (10k runs)
make test-contract CONTRACT=TimelockVulnerabilityTest
make slither                  # static analysis
make coverage                 # forge coverage
make deploy-local             # deploy to local Anvil
make deploy-amoy              # deploy to Polygon Amoy
bash attack-demo.sh           # run the vulnerable reentrancy demo
```
