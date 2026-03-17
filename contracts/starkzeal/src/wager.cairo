// SPDX-License-Identifier: MIT
//
// StarkZeal Escrow v2.0.0
//
// Trustless 1v1 wager escrow for competitive gaming on Starknet.
//
// Architecture
// ────────────
// Three roles interact with this contract:
//
//   Player  ──deposit()──►  Escrow  ◄──settle()/refund()── Oracle (backend)
//                             │
//                    Owner ──►│ admin config, pause, upgrade, emergency_refund
//
// Match lifecycle on-chain:
//
//   1. Player A calls deposit(match_id, token, amount)
//      → sets the token and wager amount for this match
//      → transfers tokens from player into escrow via ERC20.transfer_from
//
//   2. Player B calls deposit(match_id, token, amount)
//      → must use same token and same amount as Player A
//      → escrow now holds 2× wager (the "pot")
//
//   3a. Oracle calls settle(match_id, winner)
//       → winner receives pot minus commission
//       → treasury receives commission
//
//   3b. Oracle calls refund(match_id, [player_a, player_b])
//       → each player receives their wager back (cancel / draw / dispute)
//
// Storage design
// ──────────────
// Intentionally minimal — backend tracks player addresses off-chain.
// On-chain we store only what's needed for trustless verification:
//
//   match_tokens    — which ERC20 token (prevents fake-token attacks)
//   wager_amounts   — wager per player (enforces equal stakes)
//   deposit_count   — how many deposited (enforces max 2, computes pot)
//   deposited       — bool per (match, player) (double-deposit & winner check)
//   settled         — bool per match (replay protection)
//   allowed_tokens  — token whitelist
//
// Security
// ────────
// - Checks-Effects-Interactions (CEI) pattern in all mutating functions
// - OpenZeppelin Ownable, Pausable, Upgradeable components
// - MAX_COMMISSION_BPS cap (20%) enforced in constructor and setter
// - MAX_PLAYERS = 2 enforced in deposit
// - Equal wager enforcement (second deposit must match first)
// - Winner must be a verified depositor
// - Refund must account for entire pot (no locked funds)
// - emergency_refund allows owner to bypass oracle if key is lost

use starknet::ContractAddress;
use starknet::ClassHash;

/// External interface for the Escrow contract.
///
/// Function signatures here MUST remain stable — the Rails backend
/// (`Starknet::TransactionSender`) calls `settle` and `refund` via starkli
/// using positional calldata derived from these signatures.
#[starknet::interface]
pub trait IEscrow<TContractState> {
    // ── Player ──

    /// Deposit wager into escrow for a given match.
    ///
    /// The first deposit sets the token and wager amount for the match.
    /// The second deposit must use the same token and exact same amount.
    /// Requires prior ERC20 approval (allowance) for this contract.
    ///
    /// Checks: not paused, amount > 0, match not settled, token whitelisted,
    ///         caller hasn't deposited yet, less than 2 deposits so far.
    ///
    /// Emits: `Deposited`
    fn deposit(ref self: TContractState, match_id: u64, token: ContractAddress, amount: u256);

    // ── Oracle (backend) ──

    /// Settle a match: pay the winner, send commission to treasury.
    ///
    /// Only callable by the oracle address. The winner must be a verified
    /// depositor for this match. Pot is computed as wager × deposit_count.
    /// Commission = pot × commission_bps / 10000.
    ///
    /// Checks: caller is oracle, match not settled, pot > 0, winner deposited.
    ///
    /// Emits: `Settled`
    fn settle(ref self: TContractState, match_id: u64, winner: ContractAddress);

    /// Settle a draw: deduct commission, split remainder equally between players.
    ///
    /// Only callable by the oracle address. Both players must have deposited.
    /// Commission is taken from the pot, remainder is split equally.
    ///
    /// Calldata format from Rails: [match_id, players.len, player_0, player_1]
    ///
    /// Checks: caller is oracle, match not settled, deposit_count == 2,
    ///         pot > 0, all players deposited, no duplicates.
    ///
    /// Emits: `Settled` (with winner = zero address to indicate draw)
    fn settle_draw(ref self: TContractState, match_id: u64, players: Span<ContractAddress>);

    /// Refund all players their wager (cancel or dispute).
    ///
    /// Only callable by the oracle address. The `players` span must include
    /// every depositor — the contract verifies each address deposited and
    /// that wager × len(players) equals the pot (no funds left behind).
    ///
    /// Calldata format from Rails: [match_id, players.len, player_0, player_1]
    ///
    /// Checks: caller is oracle, match not settled, pot > 0, all players
    ///         deposited, total refund == pot.
    ///
    /// Emits: `Refunded`
    fn refund(ref self: TContractState, match_id: u64, players: Span<ContractAddress>);

    // ── Admin (owner-only) ──

    /// Replace the oracle address. Emits `OracleUpdated`.
    fn set_oracle(ref self: TContractState, new_oracle: ContractAddress);

    /// Update commission rate (basis points, max 2000 = 20%). Emits `CommissionUpdated`.
    fn set_commission_bps(ref self: TContractState, bps: u16);

    /// Replace the treasury address. Emits `TreasuryUpdated`.
    fn set_treasury(ref self: TContractState, treasury: ContractAddress);

    /// Add a token to the whitelist. Emits `TokenAllowed`.
    fn add_allowed_token(ref self: TContractState, token: ContractAddress);

    /// Remove a token from the whitelist. Emits `TokenRemoved`.
    /// Existing matches using this token can still be settled/refunded.
    fn remove_allowed_token(ref self: TContractState, token: ContractAddress);

    /// Replace the contract's class hash (upgrade). Emits OZ `Upgraded`.
    fn upgrade(ref self: TContractState, new_class_hash: ClassHash);

    /// Emergency refund by owner when oracle key is lost or compromised.
    ///
    /// Identical to `refund` but callable by owner instead of oracle.
    /// Cannot direct funds to arbitrary addresses — only refunds verified
    /// depositors for the exact wager amount.
    fn emergency_refund(ref self: TContractState, match_id: u64, players: Span<ContractAddress>);

    // ── Views (free, no gas) ──

    /// ERC20 token address used for this match (zero if no deposits yet).
    fn get_token_for_match(self: @TContractState, match_id: u64) -> ContractAddress;

    /// Wager amount per player for this match (zero if no deposits yet).
    fn get_wager_amount(self: @TContractState, match_id: u64) -> u256;

    /// Number of deposits received for this match (0, 1, or 2).
    fn get_deposit_count(self: @TContractState, match_id: u64) -> u8;

    /// Whether a specific player has deposited for this match.
    fn has_deposited(self: @TContractState, match_id: u64, player: ContractAddress) -> bool;

    /// Whether a match has been settled or refunded.
    fn is_settled(self: @TContractState, match_id: u64) -> bool;

    /// Whether a token is in the whitelist.
    fn is_token_allowed(self: @TContractState, token: ContractAddress) -> bool;

    /// Current oracle address.
    fn get_oracle(self: @TContractState) -> ContractAddress;

    /// Current commission rate in basis points (1 bp = 0.01%).
    fn get_commission_bps(self: @TContractState) -> u16;

    /// Current treasury address.
    fn get_treasury(self: @TContractState) -> ContractAddress;

    /// Contract version identifier.
    fn get_version(self: @TContractState) -> felt252;
}

#[starknet::contract]
pub mod Escrow {
    use starknet::{ContractAddress, ClassHash, get_caller_address};
    use starknet::storage::{
        Map, StoragePointerReadAccess, StoragePointerWriteAccess, StorageMapReadAccess,
        StorageMapWriteAccess,
    };
    use core::num::traits::Zero;
    use super::IEscrow;
    use crate::errors::Errors;

    // ── OpenZeppelin Components ──
    //
    // OwnableComponent  — owner management, assert_only_owner(), transfer_ownership()
    // PausableComponent  — is_paused(), assert_not_paused() (pause/unpause exposed below)
    // UpgradeableComponent — replace_class_syscall wrapper with Upgraded event

    use openzeppelin_access::ownable::OwnableComponent;
    use openzeppelin_security::PausableComponent;
    use openzeppelin_upgrades::UpgradeableComponent;

    component!(path: OwnableComponent, storage: ownable, event: OwnableEvent);
    component!(path: PausableComponent, storage: pausable, event: PausableEvent);
    component!(path: UpgradeableComponent, storage: upgradeable, event: UpgradeableEvent);

    // Embed Ownable ABI: owner(), transfer_ownership()
    // Using OwnableImpl (not OwnableMixinImpl) to exclude renounce_ownership() —
    // renouncing would permanently brick all admin functions including emergency_refund.
    #[abi(embed_v0)]
    impl OwnableImpl = OwnableComponent::OwnableImpl<ContractState>;
    impl OwnableInternalImpl = OwnableComponent::InternalImpl<ContractState>;

    // Embed Pausable ABI: is_paused()
    #[abi(embed_v0)]
    impl PausableImpl = PausableComponent::PausableImpl<ContractState>;
    impl PausableInternalImpl = PausableComponent::InternalImpl<ContractState>;

    // Upgradeable: internal only — we wrap it behind owner check in IEscrow::upgrade
    impl UpgradeableInternalImpl = UpgradeableComponent::InternalImpl<ContractState>;

    // ── Constants ──

    /// Contract version for class hash uniqueness.
    const VERSION: felt252 = 'v2.0.0';

    /// Maximum commission: 20% (2000 basis points).
    /// Enforced in constructor and set_commission_bps.
    const MAX_COMMISSION_BPS: u16 = 2000;

    /// Maximum players per match (1v1 wager).
    const MAX_PLAYERS: u8 = 2;

    // ── Minimal ERC20 interface for token transfers ──

    #[starknet::interface]
    trait IERC20<TContractState> {
        fn transfer_from(
            ref self: TContractState,
            sender: ContractAddress,
            recipient: ContractAddress,
            amount: u256,
        ) -> bool;
        fn transfer(ref self: TContractState, recipient: ContractAddress, amount: u256) -> bool;
    }

    // ── Storage ──

    #[storage]
    struct Storage {
        // OpenZeppelin component storage
        #[substorage(v0)]
        ownable: OwnableComponent::Storage,
        #[substorage(v0)]
        pausable: PausableComponent::Storage,
        #[substorage(v0)]
        upgradeable: UpgradeableComponent::Storage,

        // Configuration (written rarely, by admin)
        oracle: ContractAddress,
        treasury: ContractAddress,
        commission_bps: u16,

        // Per-match state (written during deposit/settle/refund)
        match_tokens: Map<u64, ContractAddress>,
        wager_amounts: Map<u64, u256>,
        deposit_count: Map<u64, u8>,
        deposited: Map<(u64, ContractAddress), bool>,
        settled: Map<u64, bool>,

        // Global config
        allowed_tokens: Map<ContractAddress, bool>,
    }

    // ── Events ──

    #[event]
    #[derive(Drop, starknet::Event)]
    pub enum Event {
        #[flat]
        OwnableEvent: OwnableComponent::Event,
        #[flat]
        PausableEvent: PausableComponent::Event,
        #[flat]
        UpgradeableEvent: UpgradeableComponent::Event,
        Deposited: Deposited,
        Settled: Settled,
        Refunded: Refunded,
        OracleUpdated: OracleUpdated,
        TreasuryUpdated: TreasuryUpdated,
        CommissionUpdated: CommissionUpdated,
        TokenAllowed: TokenAllowed,
        TokenRemoved: TokenRemoved,
    }

    /// Emitted when a player deposits a wager.
    #[derive(Drop, starknet::Event)]
    pub struct Deposited {
        #[key]
        pub match_id: u64,
        pub player: ContractAddress,
        pub token: ContractAddress,
        pub amount: u256,
    }

    /// Emitted when oracle settles a match (winner paid, commission taken).
    #[derive(Drop, starknet::Event)]
    pub struct Settled {
        #[key]
        pub match_id: u64,
        pub winner: ContractAddress,
        pub token: ContractAddress,
        pub payout: u256,
        pub commission: u256,
    }

    /// Emitted when oracle or owner refunds a match.
    #[derive(Drop, starknet::Event)]
    pub struct Refunded {
        #[key]
        pub match_id: u64,
        pub token: ContractAddress,
        pub total: u256,
    }

    /// Emitted when the oracle address is changed.
    #[derive(Drop, starknet::Event)]
    pub struct OracleUpdated {
        pub old_oracle: ContractAddress,
        pub new_oracle: ContractAddress,
    }

    /// Emitted when the treasury address is changed.
    #[derive(Drop, starknet::Event)]
    pub struct TreasuryUpdated {
        pub old_treasury: ContractAddress,
        pub new_treasury: ContractAddress,
    }

    /// Emitted when the commission rate is changed.
    #[derive(Drop, starknet::Event)]
    pub struct CommissionUpdated {
        pub old_bps: u16,
        pub new_bps: u16,
    }

    /// Emitted when a token is added to the whitelist.
    #[derive(Drop, starknet::Event)]
    pub struct TokenAllowed {
        pub token: ContractAddress,
    }

    /// Emitted when a token is removed from the whitelist.
    #[derive(Drop, starknet::Event)]
    pub struct TokenRemoved {
        pub token: ContractAddress,
    }

    // ── Constructor ──

    /// Deploy a new Escrow instance.
    ///
    /// # Arguments
    /// * `owner`          — contract owner (can configure, pause, upgrade, emergency refund)
    /// * `oracle`         — backend wallet authorized to settle/refund matches
    /// * `treasury`       — address that receives commission from settlements
    /// * `commission_bps` — commission in basis points (max 2000 = 20%)
    #[constructor]
    fn constructor(
        ref self: ContractState,
        owner: ContractAddress,
        oracle: ContractAddress,
        treasury: ContractAddress,
        commission_bps: u16,
    ) {
        assert(!oracle.is_zero(), Errors::ZERO_ADDRESS);
        assert(!treasury.is_zero(), Errors::ZERO_ADDRESS);
        assert(commission_bps <= MAX_COMMISSION_BPS, Errors::COMMISSION_TOO_HIGH);

        self.ownable.initializer(owner);
        self.oracle.write(oracle);
        self.treasury.write(treasury);
        self.commission_bps.write(commission_bps);
    }

    // ── IEscrow implementation ──

    #[abi(embed_v0)]
    impl EscrowImpl of IEscrow<ContractState> {
        // ── Player action ──

        fn deposit(ref self: ContractState, match_id: u64, token: ContractAddress, amount: u256) {
            // Checks
            self.pausable.assert_not_paused();
            assert(amount > 0, Errors::INVALID_WAGER);
            assert(!self.settled.read(match_id), Errors::ALREADY_SETTLED);
            assert(self.allowed_tokens.read(token), Errors::TOKEN_NOT_ALLOWED);

            let caller = get_caller_address();
            assert(!self.deposited.read((match_id, caller)), Errors::ALREADY_DEPOSITED);

            let count = self.deposit_count.read(match_id);
            assert(count < MAX_PLAYERS, Errors::MATCH_FULL);

            // First deposit sets the token and wager amount for this match;
            // second deposit must match both exactly.
            let match_token = self.match_tokens.read(match_id);
            if match_token.is_zero() {
                self.match_tokens.write(match_id, token);
                self.wager_amounts.write(match_id, amount);
            } else {
                assert(match_token == token, Errors::TOKEN_MISMATCH);
                assert(amount == self.wager_amounts.read(match_id), Errors::WAGER_MISMATCH);
            }

            // Effects — state updates BEFORE external call (CEI pattern)
            self.deposited.write((match_id, caller), true);
            self.deposit_count.write(match_id, count + 1);

            // Interactions — external ERC20 call LAST
            let erc20 = IERC20Dispatcher { contract_address: token };
            let ok = erc20.transfer_from(caller, starknet::get_contract_address(), amount);
            assert(ok, Errors::TRANSFER_FAILED);

            self.emit(Deposited { match_id, player: caller, token, amount });
        }

        // ── Oracle actions ──

        fn settle(ref self: ContractState, match_id: u64, winner: ContractAddress) {
            // Checks
            self.assert_oracle();
            assert(!winner.is_zero(), Errors::ZERO_ADDRESS);
            assert(!self.settled.read(match_id), Errors::ALREADY_SETTLED);
            let count = self.deposit_count.read(match_id);
            assert(count == MAX_PLAYERS, Errors::MATCH_NOT_FULLY_FUNDED);
            let wager = self.wager_amounts.read(match_id);
            let pot = wager * count.into();
            assert(pot > 0, Errors::NOTHING_TO_SETTLE);
            assert(self.deposited.read((match_id, winner)), Errors::WINNER_NOT_PLAYER);

            let token = self.match_tokens.read(match_id);
            let commission = (pot * self.commission_bps.read().into()) / 10000;
            let payout = pot - commission;

            // Effects (CEI)
            self.settled.write(match_id, true);

            // Interactions
            let erc20 = IERC20Dispatcher { contract_address: token };
            let ok = erc20.transfer(winner, payout);
            assert(ok, Errors::TRANSFER_FAILED);

            if commission > 0 {
                let ok2 = erc20.transfer(self.treasury.read(), commission);
                assert(ok2, Errors::TRANSFER_FAILED);
            }

            self.emit(Settled { match_id, winner, token, payout, commission });
        }

        fn settle_draw(ref self: ContractState, match_id: u64, players: Span<ContractAddress>) {
            // Checks
            self.assert_oracle();
            assert(!self.settled.read(match_id), Errors::ALREADY_SETTLED);
            let count = self.deposit_count.read(match_id);
            assert(count == MAX_PLAYERS, Errors::MATCH_NOT_FULLY_FUNDED);
            let wager = self.wager_amounts.read(match_id);
            let pot = wager * count.into();
            assert(pot > 0, Errors::NOTHING_TO_SETTLE);

            // Verify all players deposited and no duplicates
            let mut i: u32 = 0;
            while i < players.len() {
                assert(
                    self.deposited.read((match_id, *players.at(i))),
                    Errors::PLAYER_NOT_DEPOSITOR,
                );
                let mut j: u32 = i + 1;
                while j < players.len() {
                    assert(*players.at(i) != *players.at(j), Errors::DUPLICATE_PLAYER);
                    j += 1;
                };
                i += 1;
            };
            let total_players: u256 = players.len().into();
            assert(total_players * wager == pot, Errors::INCOMPLETE_REFUND);

            let token = self.match_tokens.read(match_id);
            let commission = (pot * self.commission_bps.read().into()) / 10000;
            let remainder = pot - commission;
            let per_player = remainder / total_players;

            // Effects (CEI)
            self.settled.write(match_id, true);

            // Interactions
            let erc20 = IERC20Dispatcher { contract_address: token };
            i = 0;
            while i < players.len() {
                let ok = erc20.transfer(*players.at(i), per_player);
                assert(ok, Errors::TRANSFER_FAILED);
                i += 1;
            };

            if commission > 0 {
                let ok2 = erc20.transfer(self.treasury.read(), commission);
                assert(ok2, Errors::TRANSFER_FAILED);
            }

            // Emit Settled with zero winner to indicate draw
            self.emit(Settled {
                match_id,
                winner: core::num::traits::Zero::zero(),
                token,
                payout: per_player,
                commission,
            });
        }

        fn refund(ref self: ContractState, match_id: u64, players: Span<ContractAddress>) {
            self.assert_oracle();
            self._refund_internal(match_id, players);
        }

        // ── Admin (owner-only) ──

        fn set_oracle(ref self: ContractState, new_oracle: ContractAddress) {
            self.ownable.assert_only_owner();
            assert(!new_oracle.is_zero(), Errors::ZERO_ADDRESS);
            let old_oracle = self.oracle.read();
            self.oracle.write(new_oracle);
            self.emit(OracleUpdated { old_oracle, new_oracle });
        }

        fn set_commission_bps(ref self: ContractState, bps: u16) {
            self.ownable.assert_only_owner();
            assert(bps <= MAX_COMMISSION_BPS, Errors::COMMISSION_TOO_HIGH);
            let old_bps = self.commission_bps.read();
            self.commission_bps.write(bps);
            self.emit(CommissionUpdated { old_bps, new_bps: bps });
        }

        fn set_treasury(ref self: ContractState, treasury: ContractAddress) {
            self.ownable.assert_only_owner();
            assert(!treasury.is_zero(), Errors::ZERO_ADDRESS);
            let old_treasury = self.treasury.read();
            self.treasury.write(treasury);
            self.emit(TreasuryUpdated { old_treasury, new_treasury: treasury });
        }

        fn add_allowed_token(ref self: ContractState, token: ContractAddress) {
            self.ownable.assert_only_owner();
            assert(!token.is_zero(), Errors::ZERO_ADDRESS);
            self.allowed_tokens.write(token, true);
            self.emit(TokenAllowed { token });
        }

        fn remove_allowed_token(ref self: ContractState, token: ContractAddress) {
            self.ownable.assert_only_owner();
            self.allowed_tokens.write(token, false);
            self.emit(TokenRemoved { token });
        }

        fn upgrade(ref self: ContractState, new_class_hash: ClassHash) {
            self.ownable.assert_only_owner();
            assert(!new_class_hash.is_zero(), Errors::ZERO_ADDRESS);
            self.upgradeable.upgrade(new_class_hash);
        }

        fn emergency_refund(
            ref self: ContractState, match_id: u64, players: Span<ContractAddress>,
        ) {
            self.ownable.assert_only_owner();
            self._refund_internal(match_id, players);
        }

        // ── Views ──

        fn get_token_for_match(self: @ContractState, match_id: u64) -> ContractAddress {
            self.match_tokens.read(match_id)
        }

        fn get_wager_amount(self: @ContractState, match_id: u64) -> u256 {
            self.wager_amounts.read(match_id)
        }

        fn get_deposit_count(self: @ContractState, match_id: u64) -> u8 {
            self.deposit_count.read(match_id)
        }

        fn has_deposited(self: @ContractState, match_id: u64, player: ContractAddress) -> bool {
            self.deposited.read((match_id, player))
        }

        fn is_settled(self: @ContractState, match_id: u64) -> bool {
            self.settled.read(match_id)
        }

        fn is_token_allowed(self: @ContractState, token: ContractAddress) -> bool {
            self.allowed_tokens.read(token)
        }

        fn get_oracle(self: @ContractState) -> ContractAddress {
            self.oracle.read()
        }

        fn get_commission_bps(self: @ContractState) -> u16 {
            self.commission_bps.read()
        }

        fn get_treasury(self: @ContractState) -> ContractAddress {
            self.treasury.read()
        }

        fn get_version(self: @ContractState) -> felt252 {
            VERSION
        }
    }

    // ── Pausable admin ──
    //
    // Exposed as standalone externals (not part of IEscrow) because
    // OZ PausableComponent already embeds is_paused() via PausableImpl.
    // We only gate the mutation behind owner check.

    /// Pause the contract. Blocks new deposits; settle/refund still work.
    #[external(v0)]
    fn pause(ref self: ContractState) {
        self.ownable.assert_only_owner();
        self.pausable.pause();
    }

    /// Unpause the contract. Resumes deposits.
    #[external(v0)]
    fn unpause(ref self: ContractState) {
        self.ownable.assert_only_owner();
        self.pausable.unpause();
    }

    // ── Internal helpers ──

    #[generate_trait]
    impl InternalImpl of InternalTrait {
        /// Assert caller is the registered oracle.
        fn assert_oracle(self: @ContractState) {
            assert(get_caller_address() == self.oracle.read(), Errors::NOT_ORACLE);
        }

        /// Shared refund logic for both `refund` (oracle) and `emergency_refund` (owner).
        ///
        /// Verifies every address in `players` actually deposited for this match,
        /// and that wager × len(players) equals the total pot (no funds left behind).
        /// Then transfers each player their wager back and marks the match settled.
        fn _refund_internal(
            ref self: ContractState, match_id: u64, players: Span<ContractAddress>,
        ) {
            // Checks
            assert(!self.settled.read(match_id), Errors::ALREADY_SETTLED);
            let count = self.deposit_count.read(match_id);
            let wager = self.wager_amounts.read(match_id);
            let pot = wager * count.into();
            assert(pot > 0, Errors::NOTHING_TO_SETTLE);

            let mut i: u32 = 0;
            while i < players.len() {
                assert(
                    self.deposited.read((match_id, *players.at(i))),
                    Errors::PLAYER_NOT_DEPOSITOR,
                );
                // Check for duplicate addresses
                let mut j: u32 = i + 1;
                while j < players.len() {
                    assert(*players.at(i) != *players.at(j), Errors::DUPLICATE_PLAYER);
                    j += 1;
                };
                i += 1;
            };
            let refund_total = wager * players.len().into();
            assert(refund_total == pot, Errors::INCOMPLETE_REFUND);

            let token = self.match_tokens.read(match_id);

            // Effects — mark settled BEFORE transfers (CEI)
            self.settled.write(match_id, true);

            // Interactions — ERC20 transfers LAST
            let erc20 = IERC20Dispatcher { contract_address: token };
            i = 0;
            while i < players.len() {
                let ok = erc20.transfer(*players.at(i), wager);
                assert(ok, Errors::TRANSFER_FAILED);
                i += 1;
            };

            self.emit(Refunded { match_id, token, total: refund_total });
        }
    }
}
