// SPDX-License-Identifier: AGPL-3.0-or-later
pragma solidity ^0.8.33;

import {Omnibus} from '../src/Omnibus.sol';
import {Constants} from './Constants.sol';
import {DeployConstants} from './DeployConstants.sol';
import {Script, console} from 'forge-std-1.14.0/Script.sol';

/**
 * @title DeactivateVerifier
 * @dev Owner action that retires an ERC-7913 verifier on the deployed Omnibus
 *      (`setVerifierActivity(verifier, false)`). New keyed commits through it
 *      are rejected from then on. The Omnibus address is derived, never passed,
 *      exactly as in ActivateVerifier. Idempotent.
 *
 *      Activate the replacement first, or keyed commits have no verifier.
 *
 * Usage:
 *   make deactivate-verifier RPC=API_URL_BASE VERIFIER=0x...
 *
 * Environment:
 *   OMNIBUS_OWNER_PK - Private key of the Omnibus owner
 */
contract DeactivateVerifier is Script {
  function run(address verifier) external {
    uint256 ownerPk = vm.envUint('OMNIBUS_OWNER_PK');
    string memory versionLabel = DeployConstants.labelFor(block.chainid);
    address omnibusAddr = Constants.predictOmnibus(versionLabel);
    Omnibus omnibus = Omnibus(payable(omnibusAddr));

    require(omnibusAddr.code.length > 0, 'Omnibus not deployed at predicted address');
    require(omnibus.owner() == vm.addr(ownerPk), 'OMNIBUS_OWNER_PK is not the Omnibus owner');

    console.log('Version:  ', versionLabel);
    console.log('Omnibus:  ', omnibusAddr);
    console.log('Verifier: ', verifier);

    if (!omnibus.verifierActive(verifier)) {
      console.log('Verifier already inactive. Skipping.');
      return;
    }

    vm.startBroadcast(ownerPk);
    omnibus.setVerifierActivity(verifier, false);
    vm.stopBroadcast();

    require(!omnibus.verifierActive(verifier), 'Verifier deactivation failed');
    console.log('Verifier deactivated.');
  }
}
