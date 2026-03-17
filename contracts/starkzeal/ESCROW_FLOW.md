# StarkZeal Escrow — Contract Flow

## Roles

```
OWNER (admin wallet)          — configure, pause, upgrade, emergency refund
ORACLE (backend wallet)       — settle matches, refund players
TREASURY (receiving address)  — collects commission from settlements
PLAYER A / PLAYER B           — deposit wagers, play the game
```

---

## Storage (what the contract remembers)

```
match_tokens[match_id]              → ERC20 token address (e.g. STRK)
wager_amounts[match_id]             → wager per player in wei
deposit_count[match_id]             → 0, 1, or 2
deposited[(match_id, player)]       → true/false
settled[match_id]                   → true/false (one-way flag)
allowed_tokens[token]               → whitelist
oracle, treasury, commission_bps    → global config
```

---

## Match Lifecycle On-Chain

### Phase 1: Deposits

```
Player A                          Escrow Contract
   │                                    │
   ├── approve(escrow, 100 STRK) ──────►│  ERC20 allowance
   │                                    │
   ├── deposit(match_42, STRK, 100) ───►│  Checks:
   │                                    │    ✓ not paused
   │                                    │    ✓ amount > 0
   │                                    │    ✓ match not settled
   │                                    │    ✓ STRK is whitelisted
   │                                    │    ✓ Player A hasn't deposited yet
   │                                    │    ✓ deposit_count < 2
   │                                    │
   │                                    │  Effects:
   │                                    │    match_tokens[42] = STRK
   │                                    │    wager_amounts[42] = 100
   │                                    │    deposited[(42, A)] = true
   │                                    │    deposit_count[42] = 1
   │                                    │
   │                                    │  Transfer:
   │                                    │    STRK.transfer_from(A → escrow, 100)
   │                                    │
   │                              emit Deposited(42, A, STRK, 100)
```

```
Player B                          Escrow Contract
   │                                    │
   ├── approve(escrow, 100 STRK) ──────►│  ERC20 allowance
   │                                    │
   ├── deposit(match_42, STRK, 100) ───►│  Checks:
   │                                    │    ✓ same checks as above
   │                                    │    ✓ token == STRK (must match Player A)
   │                                    │    ✓ amount == 100 (must match Player A)
   │                                    │
   │                                    │  Effects:
   │                                    │    deposited[(42, B)] = true
   │                                    │    deposit_count[42] = 2
   │                                    │
   │                                    │  Transfer:
   │                                    │    STRK.transfer_from(B → escrow, 100)
   │                                    │
   │                              emit Deposited(42, B, STRK, 100)
```

**Escrow now holds 200 STRK (the "pot")**

---

### Phase 2a: Settlement (someone won)

```
Oracle (backend)                  Escrow Contract
   │                                    │
   ├── settle(match_42, Player_A) ─────►│  Checks:
   │                                    │    ✓ caller is oracle
   │                                    │    ✓ winner != 0x0
   │                                    │    ✓ match not settled
   │                                    │    ✓ deposit_count == 2
   │                                    │    ✓ pot > 0
   │                                    │    ✓ Player A deposited
   │                                    │
   │                                    │  Math:
   │                                    │    pot = 100 × 2 = 200 STRK
   │                                    │    commission = 200 × 350 / 10000 = 7 STRK
   │                                    │    payout = 200 - 7 = 193 STRK
   │                                    │
   │                                    │  Effects:
   │                                    │    settled[42] = true
   │                                    │
   │                                    │  Transfers:
   │                                    │    STRK.transfer(Player_A, 193)  ← winner
   │                                    │    STRK.transfer(treasury, 7)    ← commission
   │                                    │
   │                              emit Settled(42, A, STRK, 193, 7)
```

```
Result:
  Player A (winner):  +193 STRK  (bet 100, profit 93)
  Player B (loser):   -100 STRK
  Treasury:            +7 STRK   (3.5% commission)
```

---

### Phase 2b: Refund (cancel / draw / dispute)

```
Oracle (backend)                  Escrow Contract
   │                                    │
   ├── refund(match_42, [A, B]) ───────►│  Checks:
   │                                    │    ✓ caller is oracle
   │                                    │    ✓ match not settled
   │                                    │    ✓ pot > 0
   │                                    │    ✓ A deposited, B deposited
   │                                    │    ✓ no duplicate addresses
   │                                    │    ✓ refund_total == pot
   │                                    │
   │                                    │  Effects:
   │                                    │    settled[42] = true
   │                                    │
   │                                    │  Transfers:
   │                                    │    STRK.transfer(A, 100)
   │                                    │    STRK.transfer(B, 100)
   │                                    │
   │                              emit Refunded(42, STRK, 200)
```

```
Result:
  Player A:  ±0 STRK  (got their 100 back)
  Player B:  ±0 STRK  (got their 100 back)
  Treasury:  ±0 STRK  (no commission on refunds)
```

---

## Money Flow Diagram

```
                    deposit()                    settle()
Player A ──── 100 STRK ────►┌──────────┐──── 193 STRK ────► Winner
                             │          │
Player B ──── 100 STRK ────►│  ESCROW  │────   7 STRK ────► Treasury
                             │  (200)   │
                             └──────────┘
                                  │
                              refund()
                            100 STRK ────► Player A
                            100 STRK ────► Player B
```

---

## Admin Functions (Owner only)

| Function | What it does | When to use |
|----------|-------------|-------------|
| `set_oracle(addr)` | Change backend wallet | Oracle key rotation |
| `set_treasury(addr)` | Change commission recipient | Treasury wallet change |
| `set_commission_bps(bps)` | Change commission (max 20%) | Business decision |
| `add_allowed_token(addr)` | Whitelist new ERC20 | Add new currency |
| `remove_allowed_token(addr)` | Remove from whitelist | Deprecate currency |
| `pause()` | Block new deposits | Emergency / maintenance |
| `unpause()` | Resume deposits | After emergency |
| `upgrade(class_hash)` | Replace contract logic | New version deploy |
| `emergency_refund(id, players)` | Refund without oracle | Oracle key lost |

---

## Security Checks Summary

### deposit()
- Contract not paused
- Amount > 0
- Match not already settled
- Token is whitelisted
- Player hasn't deposited yet
- Less than 2 deposits

### settle()
- Caller is oracle
- Winner is not zero address
- Match not already settled
- Both players deposited (count == 2)
- Pot > 0
- Winner actually deposited for this match

### refund()
- Caller is oracle (or owner for emergency_refund)
- Match not already settled
- Pot > 0
- Every address in list actually deposited
- No duplicate addresses in list
- Total refund == pot (no funds left behind)

---

## Events

| Event | When | Key fields |
|-------|------|------------|
| `Deposited` | Player deposits | match_id, player, token, amount |
| `Settled` | Oracle settles | match_id, winner, payout, commission |
| `Refunded` | Oracle/owner refunds | match_id, token, total |
| `OracleUpdated` | Oracle address changed | old, new |
| `TreasuryUpdated` | Treasury address changed | old, new |
| `CommissionUpdated` | Commission rate changed | old_bps, new_bps |
| `TokenAllowed` | Token whitelisted | token |
| `TokenRemoved` | Token removed | token |

---

## Commission Math

```
commission_bps = 350  (3.5%)

pot = wager × 2
commission = pot × commission_bps / 10000
payout = pot - commission

Example: 100 STRK wager
  pot        = 200 STRK
  commission = 200 × 350 / 10000 = 7 STRK
  payout     = 200 - 7 = 193 STRK
```

1 basis point = 0.01%. Max allowed: 2000 bps = 20%.

---

## Full Rails ↔ Contract Integration

```
Rails App                    Starknet Blockchain
─────────                    ──────────────────
1. User creates match
   → Match.reserve_id       match_id = 42

2. Creator's wallet
   → approve() + deposit()  deposit_count[42] = 1

3. ConfirmDepositJob
   → polls RPC              tx status? ACCEPTED + SUCCEEDED
   → mp.deposited = true    lobby broadcast

4. Challenger's wallet
   → approve() + deposit()  deposit_count[42] = 2

5. ConfirmDepositJob
   → both deposited?        match.confirm_funded! → "matched"
   → AutoVerifyMatchJob     (5 min delay)

6. AutoVerifyMatchJob
   → query game API         who won?
   → Verification record    match.verify!

7. OracleSettlementJob
   → starkli invoke          settle(42, winner_addr)
   → tx confirmed           match.settle!

   OR if cancel/dispute:
   → starkli invoke          refund(42, [addr_a, addr_b])
   → tx confirmed           match.settle!
```
