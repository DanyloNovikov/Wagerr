// Starknet deposit helper — uses wallet's injected account.execute()
// Contract has a single `deposit(match_id: u64, token: ContractAddress, amount: u256)` function
// for both creator and joiner.

const ESCROW_ADDRESS = () =>
  document.querySelector('meta[name="escrow-contract-address"]')?.content

// Split a BigInt value into Uint256 {low, high} as hex strings
function toUint256(value) {
  const bn = BigInt(value)
  const low = bn & ((1n << 128n) - 1n)
  const high = bn >> 128n
  return { low: "0x" + low.toString(16), high: "0x" + high.toString(16) }
}

// Build a multicall: approve + deposit (same for both creator and joiner)
function buildDepositMulticall(tokenAddress, matchId, wagerWei) {
  const escrow = ESCROW_ADDRESS()
  const amount = toUint256(wagerWei)

  return [
    {
      contractAddress: tokenAddress,
      entrypoint: "approve",
      calldata: [escrow, amount.low, amount.high]
    },
    {
      contractAddress: escrow,
      entrypoint: "deposit",
      calldata: [matchId.toString(), tokenAddress, amount.low, amount.high]
    }
  ]
}

// Get the connected wallet's account object (already enabled)
export function getWalletAccount() {
  const starknet = window.starknet_braavos || window.starknet_argentX || window.starknet
  if (!starknet) return null
  return starknet.account || null
}

// Enable the wallet and return the account object
export async function ensureWalletAccount() {
  const starknet = window.starknet_braavos || window.starknet_argentX || window.starknet
  if (!starknet) return null
  try {
    await starknet.enable()
    return starknet.account || null
  } catch {
    return null
  }
}

// Execute approve + deposit in a single wallet popup
export async function executeCreateDeposit(account, tokenAddress, matchId, wagerWei) {
  const calls = buildDepositMulticall(tokenAddress, matchId, wagerWei)
  return await account.execute(calls)
}

export async function executeJoinDeposit(account, tokenAddress, matchId, wagerWei) {
  const calls = buildDepositMulticall(tokenAddress, matchId, wagerWei)
  return await account.execute(calls)
}

// Confirm a deposit tx_hash with the backend.
// Accepts an optional fetchFn (e.g. fetchWithTimeout) — defaults to global fetch.
export async function confirmDeposit(matchId, txHash, authToken, fetchFn = fetch) {
  const resp = await fetchFn(`/matches/${matchId}/confirm_deposit`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Authorization": `Bearer ${authToken}`
    },
    body: JSON.stringify({ tx_hash: txHash })
  }, 30000)
  if (resp.status === 401) {
    const err = new Error("Session expired")
    err.status = 401
    throw err
  }
  return await resp.json()
}
