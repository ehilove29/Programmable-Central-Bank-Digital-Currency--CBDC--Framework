import { describe, it, expect, beforeEach } from 'vitest';
import { Clarinet, Tx, Chain, Account, types } from '@hirosystems/clarinet-sdk';

const CONTRACT_NAME = 'cbdc-framework';

describe('CBDC Framework Tests', () => {
  let chain;
  let accounts;
  let deployer;
  let wallet1;
  let wallet2;

  beforeEach(() => {
    const clarinet = new Clarinet();
    chain = clarinet.createEmptyChain();
    accounts = clarinet.getAccounts();
    deployer = accounts.get('deployer');
    wallet1 = accounts.get('wallet_1');
    wallet2 = accounts.get('wallet_2');
  });

  describe('Basic Currency Operations', () => {
    it('should initialize account successfully', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet1.address), types.ascii('retail')],
          deployer.address
        ),
      ]);

      expect(block.receipts).toHaveLength(1);
      expect(block.receipts[0].result).toEqual(types.ok(types.bool(true)));
    });

    it('should mint currency to initialized account', () => {
      // First initialize account
      let block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet1.address), types.ascii('retail')],
          deployer.address
        ),
      ]);

      expect(block.receipts[0].result).toEqual(types.ok(types.bool(true)));

      // Then mint currency
      block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'mint',
          [types.principal(wallet1.address), types.uint(1000000)], // 1.0 currency
          deployer.address
        ),
      ]);

      expect(block.receipts[0].result).toEqual(types.ok(types.bool(true)));

      // Check balance
      const balance = chain.callReadOnlyFn(
        CONTRACT_NAME,
        'get-balance',
        [types.principal(wallet1.address)],
        deployer.address
      );

      expect(balance.result).toEqual(types.uint(1000000));
    });

    it('should transfer currency between accounts', () => {
      // Initialize both accounts
      let block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet1.address), types.ascii('retail')],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet2.address), types.ascii('retail')],
          deployer.address
        ),
      ]);

      expect(block.receipts).toHaveLength(2);

      // Mint to wallet1
      block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'mint',
          [types.principal(wallet1.address), types.uint(1000000)],
          deployer.address
        ),
      ]);

      expect(block.receipts[0].result).toEqual(types.ok(types.bool(true)));

      // Transfer from wallet1 to wallet2
      block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'transfer',
          [types.principal(wallet2.address), types.uint(500000)], // 0.5 currency
          wallet1.address
        ),
      ]);

      expect(block.receipts[0].result).toEqual(types.ok(types.bool(true)));

      // Check balances
      const balance1 = chain.callReadOnlyFn(
        CONTRACT_NAME,
        'get-balance',
        [types.principal(wallet1.address)],
        deployer.address
      );

      const balance2 = chain.callReadOnlyFn(
        CONTRACT_NAME,
        'get-balance',
        [types.principal(wallet2.address)],
        deployer.address
      );

      expect(balance1.result).toEqual(types.uint(500000));
      expect(balance2.result).toEqual(types.uint(500000));
    });

    it('should burn currency from account', () => {
      // Initialize and mint
      let block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet1.address), types.ascii('retail')],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'mint',
          [types.principal(wallet1.address), types.uint(1000000)],
          deployer.address
        ),
      ]);

      // Burn some currency
      block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'burn',
          [types.uint(300000)], // Burn 0.3 currency
          wallet1.address
        ),
      ]);

      expect(block.receipts[0].result).toEqual(types.ok(types.bool(true)));

      // Check balance
      const balance = chain.callReadOnlyFn(
        CONTRACT_NAME,
        'get-balance',
        [types.principal(wallet1.address)],
        deployer.address
      );

      expect(balance.result).toEqual(types.uint(700000));
    });
  });

  describe('Programmable Features', () => {
    it('should create conditional transfer', () => {
      // Setup accounts with balance
      let block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet1.address), types.ascii('retail')],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet2.address), types.ascii('retail')],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'mint',
          [types.principal(wallet1.address), types.uint(1000000)],
          deployer.address
        ),
      ]);

      // Create conditional transfer
      block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'create-conditional-transfer',
          [
            types.principal(wallet2.address),
            types.uint(500000),
            types.ascii('secret-code'),
            types.uint(12345),
            types.uint(1000) // Expires after 1000 transactions
          ],
          wallet1.address
        ),
      ]);

      expect(block.receipts[0].result).toEqual(types.ok(types.uint(1))); // Returns transfer ID

      // Check that amount is locked (wallet1 balance reduced)
      const balance1 = chain.callReadOnlyFn(
        CONTRACT_NAME,
        'get-balance',
        [types.principal(wallet1.address)],
        deployer.address
      );

      expect(balance1.result).toEqual(types.uint(500000)); // 1000000 - 500000
    });

    it('should execute conditional transfer with correct proof', () => {
      // Setup and create conditional transfer (same as above)
      let block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet1.address), types.ascii('retail')],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet2.address), types.ascii('retail')],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'mint',
          [types.principal(wallet1.address), types.uint(1000000)],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'create-conditional-transfer',
          [
            types.principal(wallet2.address),
            types.uint(500000),
            types.ascii('secret-code'),
            types.uint(12345),
            types.uint(1000)
          ],
          wallet1.address
        ),
      ]);

      // Execute with correct proof
      block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'execute-conditional-transfer',
          [types.uint(1), types.uint(12345)], // Transfer ID 1, correct proof
          wallet1.address
        ),
      ]);

      expect(block.receipts[0].result).toEqual(types.ok(types.bool(true)));

      // Check wallet2 received the funds
      const balance2 = chain.callReadOnlyFn(
        CONTRACT_NAME,
        'get-balance',
        [types.principal(wallet2.address)],
        deployer.address
      );

      expect(balance2.result).toEqual(types.uint(500000));
    });

    it('should reject conditional transfer with wrong proof', () => {
      // Setup and create conditional transfer
      let block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet1.address), types.ascii('retail')],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet2.address), types.ascii('retail')],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'mint',
          [types.principal(wallet1.address), types.uint(1000000)],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'create-conditional-transfer',
          [
            types.principal(wallet2.address),
            types.uint(500000),
            types.ascii('secret-code'),
            types.uint(12345),
            types.uint(1000)
          ],
          wallet1.address
        ),
      ]);

      // Execute with wrong proof
      block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'execute-conditional-transfer',
          [types.uint(1), types.uint(54321)], // Transfer ID 1, wrong proof
          wallet1.address
        ),
      ]);

      expect(block.receipts[0].result).toEqual(types.err(types.uint(107))); // ERR_CONDITIONS_NOT_MET
    });
  });

  describe('Compliance Features', () => {
    it('should freeze and unfreeze accounts', () => {
      // Initialize account
      let block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet1.address), types.ascii('retail')],
          deployer.address
        ),
      ]);

      // Freeze account
      block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'set-account-frozen',
          [types.principal(wallet1.address), types.bool(true)],
          deployer.address
        ),
      ]);

      expect(block.receipts[0].result).toEqual(types.ok(types.bool(true)));

      // Check account status
      const status = chain.callReadOnlyFn(
        CONTRACT_NAME,
        'get-account-status',
        [types.principal(wallet1.address)],
        deployer.address
      );

      expect(status.result).toEqual(
        types.some(
          types.tuple({
            frozen: types.bool(true),
            'kyc-verified': types.bool(false),
            'account-type': types.ascii('retail'),
            'created-at': types.uint(1)
          })
        )
      );
    });

    it('should prevent transfers from frozen accounts', () => {
      // Setup account with balance and freeze it
      let block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet1.address), types.ascii('retail')],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet2.address), types.ascii('retail')],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'mint',
          [types.principal(wallet1.address), types.uint(1000000)],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'set-account-frozen',
          [types.principal(wallet1.address), types.bool(true)],
          deployer.address
        ),
      ]);

      // Try to transfer from frozen account
      block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'transfer',
          [types.principal(wallet2.address), types.uint(500000)],
          wallet1.address
        ),
      ]);

      expect(block.receipts[0].result).toEqual(types.err(types.uint(102))); // ERR_FROZEN_ACCOUNT
    });
  });

  describe('Read-only Functions', () => {
    it('should return correct currency info', () => {
      const currencyInfo = chain.callReadOnlyFn(
        CONTRACT_NAME,
        'get-currency-info',
        [],
        deployer.address
      );

      expect(currencyInfo.result).toEqual(
        types.tuple({
          name: types.ascii('Digital Currency'),
          symbol: types.ascii('DCUR'),
          decimals: types.uint(6),
          'total-supply': types.uint(0)
        })
      );
    });

    it('should return correct total supply after minting', () => {
      // Mint some currency
      let block = chain.mineBlock([
        Tx.contractCall(
          CONTRACT_NAME,
          'initialize-account',
          [types.principal(wallet1.address), types.ascii('retail')],
          deployer.address
        ),
        Tx.contractCall(
          CONTRACT_NAME,
          'mint',
          [types.principal(wallet1.address), types.uint(2000000)],
          deployer.address
        ),
      ]);

      const totalSupply = chain.callReadOnlyFn(
        CONTRACT_NAME,
        'get-total-supply',
        [],
        deployer.address
      );

      expect(totalSupply.result).toEqual(types.uint(2000000));
    });
  });
});