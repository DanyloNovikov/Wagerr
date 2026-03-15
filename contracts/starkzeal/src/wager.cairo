use starknet::ContractAddress;

#[starknet::interface]
pub trait IEscrow<TContractState> {
    /// Player deposits wager into escrow. Token address determines currency.
    fn deposit(ref self: TContractState, match_id: u64, token: ContractAddress, amount: u256);

    /// Oracle settles: pays winner minus commission. Only oracle.
    fn settle(ref self: TContractState, match_id: u64, winner: ContractAddress);

    /// Oracle refunds: returns each player's deposit. Only oracle.
    fn refund(ref self: TContractState, match_id: u64, players: Span<ContractAddress>);

    // Admin
    fn set_oracle(ref self: TContractState, new_oracle: ContractAddress);
    fn set_commission_bps(ref self: TContractState, bps: u16);
    fn set_treasury(ref self: TContractState, treasury: ContractAddress);
    fn add_allowed_token(ref self: TContractState, token: ContractAddress);
    fn remove_allowed_token(ref self: TContractState, token: ContractAddress);

    // Views
    fn get_balance(self: @TContractState, match_id: u64) -> u256;
    fn get_token_for_match(self: @TContractState, match_id: u64) -> ContractAddress;
    fn get_player_deposit(self: @TContractState, match_id: u64, player: ContractAddress) -> u256;
    fn is_settled(self: @TContractState, match_id: u64) -> bool;
    fn is_token_allowed(self: @TContractState, token: ContractAddress) -> bool;
    fn get_oracle(self: @TContractState) -> ContractAddress;
    fn get_commission_bps(self: @TContractState) -> u16;
    fn get_treasury(self: @TContractState) -> ContractAddress;
}

#[starknet::contract]
pub mod Escrow {
    use starknet::{ContractAddress, get_caller_address};
    use starknet::storage::{
        Map, StoragePointerReadAccess, StoragePointerWriteAccess, StorageMapReadAccess,
        StorageMapWriteAccess,
    };
    use core::num::traits::Zero;
    use super::IEscrow;
    use crate::errors::Errors;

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

    #[storage]
    struct Storage {
        owner: ContractAddress,
        oracle: ContractAddress,
        treasury: ContractAddress,
        commission_bps: u16,
        // match_id -> token address used for this match
        match_tokens: Map<u64, ContractAddress>,
        // match_id -> total balance held in escrow
        balances: Map<u64, u256>,
        // (match_id, player) -> amount deposited
        deposits: Map<(u64, ContractAddress), u256>,
        // match_id -> settled flag
        settled: Map<u64, bool>,
        // token address -> allowed flag
        allowed_tokens: Map<ContractAddress, bool>,
    }

    #[event]
    #[derive(Drop, starknet::Event)]
    pub enum Event {
        Deposited: Deposited,
        Settled: Settled,
        Refunded: Refunded,
    }

    #[derive(Drop, starknet::Event)]
    pub struct Deposited {
        #[key]
        pub match_id: u64,
        pub player: ContractAddress,
        pub token: ContractAddress,
        pub amount: u256,
    }

    #[derive(Drop, starknet::Event)]
    pub struct Settled {
        #[key]
        pub match_id: u64,
        pub winner: ContractAddress,
        pub token: ContractAddress,
        pub payout: u256,
        pub commission: u256,
    }

    #[derive(Drop, starknet::Event)]
    pub struct Refunded {
        #[key]
        pub match_id: u64,
        pub token: ContractAddress,
        pub amount: u256,
    }

    #[constructor]
    fn constructor(
        ref self: ContractState,
        owner: ContractAddress,
        oracle: ContractAddress,
        treasury: ContractAddress,
        commission_bps: u16,
    ) {
        assert(!owner.is_zero(), Errors::ZERO_ADDRESS);
        assert(!oracle.is_zero(), Errors::ZERO_ADDRESS);
        assert(!treasury.is_zero(), Errors::ZERO_ADDRESS);

        self.owner.write(owner);
        self.oracle.write(oracle);
        self.treasury.write(treasury);
        self.commission_bps.write(commission_bps);
    }

    #[abi(embed_v0)]
    impl EscrowImpl of IEscrow<ContractState> {
        fn deposit(ref self: ContractState, match_id: u64, token: ContractAddress, amount: u256) {
            assert(amount > 0, Errors::INVALID_WAGER);
            assert(!self.settled.read(match_id), Errors::ALREADY_SETTLED);
            assert(self.allowed_tokens.read(token), Errors::TOKEN_NOT_ALLOWED);

            let caller = get_caller_address();
            let existing = self.deposits.read((match_id, caller));
            assert(existing == 0, Errors::ALREADY_DEPOSITED);

            // First deposit sets the token for this match
            let match_token = self.match_tokens.read(match_id);
            if match_token.is_zero() {
                self.match_tokens.write(match_id, token);
            } else {
                // Second player must use the same token
                assert(match_token == token, Errors::TOKEN_MISMATCH);
            }

            let erc20 = IERC20Dispatcher { contract_address: token };
            let ok = erc20.transfer_from(caller, starknet::get_contract_address(), amount);
            assert(ok, Errors::TRANSFER_FAILED);

            self.deposits.write((match_id, caller), amount);
            self.balances.write(match_id, self.balances.read(match_id) + amount);

            self.emit(Deposited { match_id, player: caller, token, amount });
        }

        fn settle(ref self: ContractState, match_id: u64, winner: ContractAddress) {
            self.assert_oracle();
            let pot = self.balances.read(match_id);
            assert(pot > 0, Errors::NOTHING_TO_SETTLE);
            assert(!self.settled.read(match_id), Errors::ALREADY_SETTLED);

            let token = self.match_tokens.read(match_id);
            let commission = (pot * self.commission_bps.read().into()) / 10000;
            let payout = pot - commission;

            let erc20 = IERC20Dispatcher { contract_address: token };

            let ok = erc20.transfer(winner, payout);
            assert(ok, Errors::TRANSFER_FAILED);

            if commission > 0 {
                let ok2 = erc20.transfer(self.treasury.read(), commission);
                assert(ok2, Errors::TRANSFER_FAILED);
            }

            self.settled.write(match_id, true);
            self.balances.write(match_id, 0);

            self.emit(Settled { match_id, winner, token, payout, commission });
        }

        fn refund(ref self: ContractState, match_id: u64, players: Span<ContractAddress>) {
            self.assert_oracle();
            let pot = self.balances.read(match_id);
            assert(pot > 0, Errors::NOTHING_TO_SETTLE);
            assert(!self.settled.read(match_id), Errors::ALREADY_SETTLED);

            let token = self.match_tokens.read(match_id);
            let erc20 = IERC20Dispatcher { contract_address: token };

            let mut total_refunded: u256 = 0;
            let mut i: u32 = 0;
            while i < players.len() {
                let player = *players.at(i);
                let amount = self.deposits.read((match_id, player));
                if amount > 0 {
                    let ok = erc20.transfer(player, amount);
                    assert(ok, Errors::TRANSFER_FAILED);
                    self.deposits.write((match_id, player), 0);
                    total_refunded += amount;
                }
                i += 1;
            };

            self.settled.write(match_id, true);
            self.balances.write(match_id, pot - total_refunded);

            self.emit(Refunded { match_id, token, amount: total_refunded });
        }

        // Admin

        fn set_oracle(ref self: ContractState, new_oracle: ContractAddress) {
            self.assert_owner();
            assert(!new_oracle.is_zero(), Errors::ZERO_ADDRESS);
            self.oracle.write(new_oracle);
        }

        fn set_commission_bps(ref self: ContractState, bps: u16) {
            self.assert_owner();
            self.commission_bps.write(bps);
        }

        fn set_treasury(ref self: ContractState, treasury: ContractAddress) {
            self.assert_owner();
            assert(!treasury.is_zero(), Errors::ZERO_ADDRESS);
            self.treasury.write(treasury);
        }

        fn add_allowed_token(ref self: ContractState, token: ContractAddress) {
            self.assert_owner();
            assert(!token.is_zero(), Errors::ZERO_ADDRESS);
            self.allowed_tokens.write(token, true);
        }

        fn remove_allowed_token(ref self: ContractState, token: ContractAddress) {
            self.assert_owner();
            self.allowed_tokens.write(token, false);
        }

        // Views

        fn get_balance(self: @ContractState, match_id: u64) -> u256 {
            self.balances.read(match_id)
        }

        fn get_token_for_match(self: @ContractState, match_id: u64) -> ContractAddress {
            self.match_tokens.read(match_id)
        }

        fn get_player_deposit(
            self: @ContractState, match_id: u64, player: ContractAddress,
        ) -> u256 {
            self.deposits.read((match_id, player))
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
    }

    #[generate_trait]
    impl InternalImpl of InternalTrait {
        fn assert_owner(self: @ContractState) {
            assert(get_caller_address() == self.owner.read(), Errors::NOT_OWNER);
        }

        fn assert_oracle(self: @ContractState) {
            assert(get_caller_address() == self.oracle.read(), Errors::NOT_ORACLE);
        }
    }
}
