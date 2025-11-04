## Overview

This PR introduces the factory-auction contract, a decentralized auction engine that enables permissionless bidding and trustless settlement for factory operations.

## Changes

### Factory Auction Contract

Implemented comprehensive auction system with the following capabilities:

**Core Functionality:**
- Auction creation with customizable parameters
- Competitive bidding with minimum increment enforcement
- Automated settlement with escrow mechanism
- Refund system for non-winning bidders
- Block-height based timing

**Data Structures:**
- Auctions map with creator, timing, and settlement details
- Bids map tracking all auction participants
- Highest bid tracking for efficient winner determination
- Bid count per auction for analytics
- Bidder auction history for complete tracking

**Public Functions:**
- `create-auction` - Initialize new auction with min bid and duration
- `place-bid` - Submit bid with STX escrow
- `settle-auction` - Finalize auction and transfer winning bid to creator
- `refund-bid` - Return funds to non-winning bidders
- `set-min-bid-increment` - Update minimum bid increment (owner only)

**Read-Only Functions:**
- `get-auction` - Retrieve auction details
- `get-bid` - Get specific bid information
- `get-highest-bid` - View current winning bid
- `get-bid-count` - Get total bids for auction
- `is-auction-active` - Check if auction is currently accepting bids
- `is-auction-ended` - Check if auction has concluded
- `get-bidder-auction-count` - Get total auctions for bidder
- `get-bidder-auction` - Retrieve bidder auction by index

## Technical Details

- Contract size: 311 lines
- Error handling: 9 custom error codes
- Escrow mechanism: Contract holds bids until settlement
- Timing: Block-height based auction windows
- Winner selection: Highest bid automatically determined
- Nonce system: Auto-incrementing auction IDs
- Default minimum increment: 100,000 micro-STX

## Testing

Contract passes `clarinet check` with zero warnings and complete syntax validation.

## Security Considerations

- Escrow system prevents double-spending
- Settlement restricted to ended auctions
- Refunds only for non-winners after settlement
- Minimum bid increment prevents spam bidding
- Creator receives winning bid only after settlement
- Block-height timing prevents manipulation
- Owner-only functions for configuration
