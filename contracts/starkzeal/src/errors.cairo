// SPDX-License-Identifier: MIT
//
// Custom error constants for the StarkZeal Escrow contract.
//
// Each constant is a short-string felt252 (max 31 ASCII chars) that becomes
// the revert reason on-chain. Wallet UIs and block explorers decode these
// automatically, so the messages are kept human-readable.
//
// Note: Ownable / Pausable / Upgradeable errors are handled by their
// respective OpenZeppelin components and are NOT listed here.

pub mod Errors {
    /// Provided address is the zero address.
    pub const ZERO_ADDRESS: felt252 = 'Zero address not allowed';

    /// Deposit amount must be greater than zero.
    pub const INVALID_WAGER: felt252 = 'Amount must be > 0';

    /// ERC20 transfer or transfer_from returned false.
    pub const TRANSFER_FAILED: felt252 = 'Token transfer failed';

    /// Caller has already deposited for this match.
    pub const ALREADY_DEPOSITED: felt252 = 'Already deposited';

    /// Match has already been settled or refunded.
    pub const ALREADY_SETTLED: felt252 = 'Match already settled';

    /// No funds held in escrow for this match (nothing to settle/refund).
    pub const NOTHING_TO_SETTLE: felt252 = 'No funds in escrow';

    /// Token is not in the allowed whitelist.
    pub const TOKEN_NOT_ALLOWED: felt252 = 'Token not allowed';

    /// Second deposit must use the same ERC20 token as the first.
    pub const TOKEN_MISMATCH: felt252 = 'Must use same token';

    /// Caller is not the registered oracle.
    pub const NOT_ORACLE: felt252 = 'Only oracle can call this';

    /// Match already has the maximum number of deposits (2).
    pub const MATCH_FULL: felt252 = 'Match already has 2 players';

    /// Second deposit amount does not match the first player's wager.
    pub const WAGER_MISMATCH: felt252 = 'Must match wager amount';

    /// Commission basis points exceed MAX_COMMISSION_BPS (2000 = 20%).
    pub const COMMISSION_TOO_HIGH: felt252 = 'Commission exceeds maximum';

    /// The specified winner address did not deposit for this match.
    pub const WINNER_NOT_PLAYER: felt252 = 'Winner not a match player';

    /// Refund total does not equal the pot (missing or extra players).
    pub const INCOMPLETE_REFUND: felt252 = 'Refund amount mismatch';

    /// Match does not have the required number of deposits (2) for settlement.
    pub const MATCH_NOT_FULLY_FUNDED: felt252 = 'Match not fully funded';

    /// Duplicate player address in refund list.
    pub const DUPLICATE_PLAYER: felt252 = 'Duplicate player address';

    /// Address did not deposit for this match (used in refund context).
    pub const PLAYER_NOT_DEPOSITOR: felt252 = 'Address not a depositor';
}
