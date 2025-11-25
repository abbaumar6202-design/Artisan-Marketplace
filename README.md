# Artisan Marketplace

Artisan Marketplace is a direct-to-consumer platform for craftspeople in developing regions. The goal is to give artisans fair, reliable access to global buyers while ensuring:

- Guaranteed minimum prices for artisans
- Transparent escrow-based payment release
- Verifiable authenticity and fair-labor practices
- Clear shipment and delivery tracking on-chain

This repository contains a Clarinet project with two Clarity smart contracts that focus on the core marketplace mechanics: payment escrow and authenticity verification.

## High-Level Design

The system is intentionally minimal and on-chain responsibilities are kept focused:

1. **`product-escrow` contract**
   - Records an escrow for each order with buyer, seller, and amount.
   - Tracks order lifecycle states: created, shipped, delivered, and refunded.
   - Calculates and records a platform fee taken from each successfully delivered order.
   - Prevents double-release or double-refund of the same order.

2. **`authenticity-verifier` contract**
   - Maintains artisan-level certifications for handmade craftsmanship and fair labor.
   - Records shipment and delivery confirmations for each order.
   - Exposes a read-only view that combines certification and shipment data into a simple authenticity verdict for an order.

There are **no cross-contract calls** between these contracts. They are designed to be used independently by the off-chain marketplace logic, which can coordinate their use in the application layer.

## Escrow Flow (product-escrow)

1. The buyer creates an order escrow on-chain.
   - Parameters include order id, seller principal, total amount, and platform fee in basis points.
   - The contract ensures the order id is unique.

2. The seller marks the order as shipped.
   - Only the registered seller for that order can call the shipment function.

3. The buyer confirms delivery.
   - Only the buyer can confirm delivery for the order.
   - On delivery confirmation, the contract records the platform fee and the net amount intended for the artisan.

4. Optional refund path.
   - Either the buyer or seller (depending on the function used) can move the order into a refunded state before delivery.

For simplicity, this contract focuses on **recording state and amounts** rather than performing STX transfers. Actual token movement can be coordinated off-chain or extended later in a backwards-compatible way.

## Authenticity & Certification Flow (authenticity-verifier)

1. Artisans register or are registered with their certifications.
   - Records whether they are handmade-certified.
   - Records whether they follow fair-labor practices.

2. Shipments are associated with an order id and artisan.
   - The contract can mark an order as shipped and later as delivered.

3. Authenticity checks.
   - A read-only function returns an object summarizing:
     - Whether the artisan has handmade certification.
     - Whether the artisan has fair-labor certification.
     - Whether shipment and delivery have been confirmed.
   - Off-chain services can use this single view to quickly decide if an order appears authentic and ethically produced.

## Project Layout

Key files and directories created by Clarinet:

- `Clarinet.toml` – Clarinet project configuration and contract registration.
- `settings/` – Network configuration files for Devnet, Testnet, and Mainnet.
- `contracts/` – Clarity contracts (will be added on the development branch).
- `tests/` – JavaScript/TypeScript tests for contracts (optional and not required to use the contracts).
- `package.json` – Node.js tooling configuration for running tests or scripts.
- `tsconfig.json` – TypeScript compiler configuration.
- `.vscode/` – VS Code integration and Clarinet tasks.

On the **`main`** branch, we keep only the project initialization files and documentation (such as this README). All contract source files live on the **`development`** branch.

## Development Workflow

1. Initialize the Clarinet project and create the remote repository.
2. Keep the `main` branch with only initialization files and documentation.
3. Create a `development` branch for contract work.
4. Generate contract stubs with `clarinet contract new`.
5. Implement contract logic in `.clar` files.
6. Run `clarinet check` frequently to ensure the contracts remain syntactically and semantically valid.
7. Open a pull request from `development` into `main` once the contracts are ready.

## Contracts Overview

**Project name**

- `Artisan-Marketplace`

**Contracts**

- `product-escrow`
- `authenticity-verifier`
