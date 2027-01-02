// A6 (docs/pq-account/plans/A6-entrypoint-v09-public-bundler.md): send a UserOperation carrying a
// real leanSPHINCS signature through a PUBLIC bundler endpoint on a testnet, against EntryPoint v0.9.
//
// Testnet only. The PQ test key is derived from a public fixed seed, so anyone can sign for the
// accounts this script creates: fund them with dust only.
//
// Usage is testnet-only: A6_CHAIN must be 11155420 (OP Sepolia) or 11155111 (Sepolia). Any other
// chain id exits before the script reads state or talks to a chain. Do not run this on a mainnet.
//
//   node --env-file=<env> scripts/pq/a6-public-bundler.mjs deploy
//   node --env-file=<env> scripts/pq/a6-public-bundler.mjs fund <salt>
//   node scripts/pq/a6-public-bundler.mjs prepare <pimlico|candide> <salt> <create: 1|0>
//   python3 -I scripts/pq/a6-sign.py <userOpHash>   > sig.hex
//   node scripts/pq/a6-public-bundler.mjs send <pimlico|candide> <sig.hex>
//
// Env: A6_DEPLOYER_KEY (deploy/fund only), A6_STATE (path of the JSON state file),
//      A6_RPC (default: the chain's public RPC), A6_CHAIN (default 11155420, OP Sepolia).
import { readFileSync, writeFileSync, existsSync } from "node:fs";
import {
    createPublicClient, createWalletClient, http, encodeFunctionData, parseAbi, parseEther,
    concatHex, toHex, pad, numberToHex, formatEther,
} from "viem";
import { privateKeyToAccount } from "viem/accounts";

const ENTRY_POINT = "0x433709009B8330FDa32311DF1C2AFA402eD8D009"; // v0.9.0
const KEY_ID = "0x46a27a89d3156055cb22c7b14daadf7bf8a9e723685da9d946d5037abe6b762c"; // test/pq/fixtures/E2EFixture.sol
const SIG_BLOB_LEN = 5682;
const DAILY_LIMIT = parseEther("0.01");
const MIN_DAILY_LIMIT = parseEther("0.001");
const CHAIN_ID = Number(process.env.A6_CHAIN || 11155420);
if (CHAIN_ID !== 11155420 && CHAIN_ID !== 11155111) {
    console.error(`A6_CHAIN must be 11155420 (OP Sepolia) or 11155111 (Sepolia); got ${process.env.A6_CHAIN ?? "(unset)"}`);
    process.exit(1);
}
const RPC = process.env.A6_RPC || (CHAIN_ID === 11155420 ? "https://sepolia.optimism.io" : "https://ethereum-sepolia-rpc.publicnode.com");
const STATE = process.env.A6_STATE || "a6-state.json";
const BUNDLERS = {
    pimlico: `https://public.pimlico.io/v2/${CHAIN_ID}/rpc`,
    candide: `https://api.candide.dev/public/v4/${CHAIN_ID}`,
};

const chain = { id: CHAIN_ID, name: `chain-${CHAIN_ID}`, nativeCurrency: { name: "ETH", symbol: "ETH", decimals: 18 }, rpcUrls: { default: { http: [RPC] } } };
const pub = createPublicClient({ chain, transport: http(RPC) });
const state = existsSync(STATE) ? JSON.parse(readFileSync(STATE, "utf8")) : {};
const save = () => writeFileSync(STATE, JSON.stringify(state, null, 2));

const factoryAbi = parseAbi([
    "function createAccount(address verifier, bytes32 keyId, uint256 dailyLimit, uint256 minDailyLimit, uint256 salt) returns (address)",
    "function getAddress(address verifier, bytes32 keyId, uint256 dailyLimit, uint256 minDailyLimit, uint256 salt) view returns (address)",
]);
const accountAbi = parseAbi(["function execute(address dest, uint256 value, bytes func)"]);
const epAbi = parseAbi([
    "struct PackedUserOperation { address sender; uint256 nonce; bytes initCode; bytes callData; bytes32 accountGasLimits; uint256 preVerificationGas; bytes32 gasFees; bytes paymasterAndData; bytes signature; }",
    "function getUserOpHash(PackedUserOperation userOp) view returns (bytes32)",
    "function getNonce(address sender, uint192 key) view returns (uint256)",
]);

function artifact(file, name) {
    const a = JSON.parse(readFileSync(`out/${file}/${name}.json`, "utf8"));
    return { abi: a.abi, bytecode: a.bytecode.object };
}

function deployer() {
    const k = process.env.A6_DEPLOYER_KEY;
    if (!k) throw new Error("A6_DEPLOYER_KEY not set");
    const account = privateKeyToAccount(k.startsWith("0x") ? k : `0x${k}`);
    return { account, wallet: createWalletClient({ account, chain, transport: http(RPC) }) };
}

async function rpc(url, method, params) {
    const r = await fetch(url, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ jsonrpc: "2.0", id: 1, method, params }) });
    const j = await r.json();
    if (j.error) throw new Error(`${method}: ${JSON.stringify(j.error)}`);
    return j.result;
}

async function deploy() {
    const { account, wallet } = deployer();
    console.log("deployer", account.address, formatEther(await pub.getBalance({ address: account.address })), "ETH");
    const put = async (key, file, name, args) => {
        const { abi, bytecode } = artifact(file, name);
        const hash = await wallet.deployContract({ abi, bytecode, args });
        const rc = await pub.waitForTransactionReceipt({ hash });
        state[key] = rc.contractAddress;
        state.deployTx = { ...(state.deployTx || {}), [key]: { hash, gasUsed: rc.gasUsed.toString() } };
        save();
        console.log(key, rc.contractAddress, "gas", rc.gasUsed.toString(), hash);
        return rc.contractAddress;
    };
    const lean = await put("leanSphincs", "LeanSphincs.sol", "LeanSphincs", []);
    const verifier = await put("verifier", "LeanSphincsKeyVerifier.sol", "LeanSphincsKeyVerifier", [lean]);
    const guard = await put("guard", "PQSharedGuard.sol", "PQSharedGuard", []);
    const impl = await put("impl", "PQAccount.sol", "PQAccount", [ENTRY_POINT, guard]);
    await put("factory", "PQAccountFactory.sol", "PQAccountFactory", [impl, ENTRY_POINT]);
    state.chainId = CHAIN_ID;
    state.deployer = account.address;
    save();
}

const accountAddress = (salt) => pub.readContract({ address: state.factory, abi: factoryAbi, functionName: "getAddress", args: [state.verifier, KEY_ID, DAILY_LIMIT, MIN_DAILY_LIMIT, BigInt(salt)] });

async function fund(salt) {
    const { wallet } = deployer();
    const to = await accountAddress(salt);
    const hash = await wallet.sendTransaction({ to, value: parseEther("0.003") });
    await pub.waitForTransactionReceipt({ hash });
    console.log("funded", to, hash);
}

const pack = (hi, lo) => concatHex([pad(numberToHex(hi), { size: 16 }), pad(numberToHex(lo), { size: 16 })]);

async function prepare(bundler, salt, create) {
    const url = BUNDLERS[bundler];
    console.log("supportedEntryPoints", await rpc(url, "eth_supportedEntryPoints", []));
    const sender = await accountAddress(salt);
    const deployed = (await pub.getCode({ address: sender })) !== undefined;
    if (create && deployed) throw new Error("account already deployed; use create=0");
    if (!create && !deployed) throw new Error("account not deployed; use create=1");
    const factoryData = encodeFunctionData({ abi: factoryAbi, functionName: "createAccount", args: [state.verifier, KEY_ID, DAILY_LIMIT, MIN_DAILY_LIMIT, BigInt(salt)] });
    const nonce = await pub.readContract({ address: ENTRY_POINT, abi: epAbi, functionName: "getNonce", args: [sender, 0n] });
    const callData = encodeFunctionData({ abi: accountAbi, functionName: "execute", args: [state.deployer, parseEther("0.0001"), "0x"] });

    let maxFeePerGas, maxPriorityFeePerGas;
    if (bundler === "pimlico") {
        const p = (await rpc(url, "pimlico_getUserOperationGasPrice", [])).standard;
        maxFeePerGas = BigInt(p.maxFeePerGas); maxPriorityFeePerGas = BigInt(p.maxPriorityFeePerGas);
    } else {
        const f = await pub.estimateFeesPerGas();
        maxFeePerGas = f.maxFeePerGas * 2n; maxPriorityFeePerGas = f.maxPriorityFeePerGas > 0n ? f.maxPriorityFeePerGas * 2n : 1000000n;
    }
    const op = {
        sender, nonce: numberToHex(nonce),
        ...(create ? { factory: state.factory, factoryData } : {}),
        callData,
        callGasLimit: numberToHex(100000n),
        // Kept under ERC-7562's MAX_VERIFICATION_GAS (500,000) on purpose.
        verificationGasLimit: numberToHex(create ? 480000n : 200000n),
        preVerificationGas: numberToHex(0n),
        maxFeePerGas: numberToHex(maxFeePerGas), maxPriorityFeePerGas: numberToHex(maxPriorityFeePerGas),
        signature: toHex(new Uint8Array(SIG_BLOB_LEN).fill(1)),
    };
    let est = null;
    try {
        est = await rpc(url, "eth_estimateUserOperationGas", [op, ENTRY_POINT]);
        console.log("bundler estimate", est);
    } catch (e) {
        console.log("estimate failed:", e.message);
    }
    // preVerificationGas: bundler's number if it gave one, else a generous fixed value.
    op.preVerificationGas = est?.preVerificationGas ? numberToHex((BigInt(est.preVerificationGas) * 12n) / 10n) : numberToHex(600000n);
    const packed = {
        sender, nonce, initCode: create ? concatHex([state.factory, factoryData]) : "0x", callData,
        accountGasLimits: pack(BigInt(op.verificationGasLimit), BigInt(op.callGasLimit)),
        preVerificationGas: BigInt(op.preVerificationGas),
        gasFees: pack(maxPriorityFeePerGas, maxFeePerGas),
        paymasterAndData: "0x", signature: "0x",
    };
    const userOpHash = await pub.readContract({ address: ENTRY_POINT, abi: epAbi, functionName: "getUserOpHash", args: [packed] });
    state.ops = { ...(state.ops || {}), [bundler]: { salt, create: !!create, op, userOpHash, estimate: est } };
    save();
    console.log("sender", sender, "create", !!create);
    console.log("userOpHash", userOpHash);
}

async function send(bundler, sigFile) {
    const url = BUNDLERS[bundler];
    const rec = state.ops[bundler];
    const signature = `0x${readFileSync(sigFile, "utf8").trim().replace(/^0x/, "")}`;
    if ((signature.length - 2) / 2 !== SIG_BLOB_LEN) throw new Error("unexpected signature length");
    const op = { ...rec.op, signature };
    const body = JSON.stringify({ jsonrpc: "2.0", id: 1, method: "eth_sendUserOperation", params: [op, ENTRY_POINT] });
    console.log("request bytes", body.length, "signature bytes", SIG_BLOB_LEN);
    const sent = await rpc(url, "eth_sendUserOperation", [op, ENTRY_POINT]);
    console.log("accepted, userOpHash", sent);
    rec.sentAt = new Date().toISOString();
    let lastReceiptError;
    for (let i = 0; i < 40; i++) {
        await new Promise((r) => setTimeout(r, 3000));
        let rc;
        try {
            rc = await rpc(url, "eth_getUserOperationReceipt", [sent]);
        } catch (e) {
            lastReceiptError = e;
            continue;
        }
        if (rc) {
            rec.receipt = { success: rc.success, actualGasUsed: rc.actualGasUsed, actualGasCost: rc.actualGasCost, txHash: rc.receipt?.transactionHash, txGasUsed: rc.receipt?.gasUsed, l1Fee: rc.receipt?.l1Fee };
            save();
            console.log("receipt", rec.receipt);
            if (rc.success !== true) process.exit(1);
            return;
        }
    }
    save();
    console.log("no receipt after 120s");
    if (lastReceiptError) console.error("last eth_getUserOperationReceipt error:", lastReceiptError.message ?? lastReceiptError);
    process.exit(1);
}

// Chain commands only. Usage with no command must not touch the RPC.
async function guardChain() {
    if (state.chainId !== undefined && state.chainId !== CHAIN_ID) {
        console.error(`state ${STATE} records chainId ${state.chainId}, but A6_CHAIN is ${CHAIN_ID}; refusing to reuse state across chains`);
        process.exit(1);
    }
    const actualChainId = await pub.getChainId();
    if (actualChainId !== CHAIN_ID) {
        console.error(`RPC at ${RPC} reports chain id ${actualChainId}, but A6_CHAIN is ${CHAIN_ID}`);
        process.exit(1);
    }
}

const [cmd, a, b, c] = process.argv.slice(2);
if (cmd === "deploy" || cmd === "fund" || cmd === "prepare" || cmd === "send") await guardChain();
if (cmd === "deploy") await deploy();
else if (cmd === "fund") await fund(a);
else if (cmd === "prepare") await prepare(a, a && b, c === "1");
else if (cmd === "send") await send(a, b);
else console.log("usage: deploy | fund <salt> | prepare <bundler> <salt> <1|0> | send <bundler> <sigfile>");
