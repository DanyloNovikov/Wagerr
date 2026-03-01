pub mod Errors {
    pub const ZERO_ADDRESS: felt252 = 'Zero address not allowed';
    pub const INVALID_WAGER: felt252 = 'Amount must be > 0';
    pub const TRANSFER_FAILED: felt252 = 'Token transfer failed';
    pub const ALREADY_DEPOSITED: felt252 = 'Already deposited';
    pub const ALREADY_SETTLED: felt252 = 'Match already settled';
    pub const NOTHING_TO_SETTLE: felt252 = 'No funds in escrow';
    pub const TOKEN_NOT_ALLOWED: felt252 = 'Token not allowed';
    pub const TOKEN_MISMATCH: felt252 = 'Must use same token';
    pub const NOT_ORACLE: felt252 = 'Only oracle can call this';
    pub const NOT_OWNER: felt252 = 'Only owner can call this';
}
