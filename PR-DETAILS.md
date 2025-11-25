# Escrow and authenticity contracts

## Summary

This pull request adds two core Clarity smart contracts for the Artisan Marketplace project:

- `product-escrow` – records order escrows between buyers and artisans and tracks lifecycle states.
- `authenticity-verifier` – tracks artisan certifications and shipment history to support authenticity checks.

The goal is to keep on-chain logic focused and easy to audit while allowing the off-chain marketplace to orchestrate higher-level workflows.

## Details

### product-escrow

- Stores a single escrow record per order id, including buyer, seller, amount, and platform-fee basis points.
- Uses explicit status codes (`created`, `shipped`, `delivered`, `refunded`) to model the order lifecycle.
- Computes the platform fee and artisan net payout when the buyer confirms delivery.
- Accumulates total platform fees across all delivered orders in a data variable.
- Exposes read-only helpers for retrieving escrow records and translating status codes to human-readable labels.

### authenticity-verifier

- Maintains an `artisan-profiles` map with handmade and fair-labor certifications plus optional metadata.
- Allows artisans to self-register or update their profile in a single transaction.
- Records shipment events per order, snapshotting the artisan's certification state at shipment time.
- Lets the shipping artisan mark an order as delivered once it has arrived.
- Provides compact read-only authenticity checks that combine shipment and certification data.

## Validation

- Contracts are registered in `Clarinet.toml` and build successfully with `clarinet check`.
- No cross-contract calls or traits are used; both contracts are self-contained.
- Public entrypoints enforce basic authorization rules (buyer vs. seller vs. artisan) where appropriate.

## Notes

- The escrow contract models value flows with amounts and fees but deliberately avoids moving STX; this keeps the example simple and focused on state.
- The authenticity contract is designed to be extended later with richer metadata (e.g., IPFS hashes or certification authority references) without breaking existing data.
