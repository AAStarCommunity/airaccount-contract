// SPDX-License-Identifier: MIT OR Apache-2.0
pragma solidity ^0.8.33;

import {Test} from "forge-std/Test.sol";
import {console2} from "forge-std/console2.sol";
import {LeanSphincs} from "../../src/pq/vendor/LeanSphincs.sol";
import {LeanSphincsKeyVerifier} from "../../src/pq/LeanSphincsKeyVerifier.sol";

/// @notice Adapter tests for one signature produced by test/pq/upstream/sphincs.py
///         (standard profile, seed 0x09 * 32, the same public key as upstream vector
///         python_key0). The bytes are copied from test/pq/fixtures/leansphincs-adapter.json.
///         This repo's fs_permissions allow reading only `out`, so the test does not call
///         vm.readFile. Nothing here calls the signer.
///
///         Message: hash || 0x00000000, passed to the verifier as m0 = hash, m1 = 0.
///         Blob: 36-byte public key (P || root) || 5646-byte signature.
contract LeanSphincsKeyVerifierTest is Test {
    uint256 internal constant PK_LEN = 36;

    bytes32 internal constant HASH = 0x2a84048aa1b446b9372d95eff1904d3c20596429c15b71e6d7e69eee89c5cad4;
    bytes32 internal constant KEY_ID = 0x46a27a89d3156055cb22c7b14daadf7bf8a9e723685da9d946d5037abe6b762c;

    LeanSphincs internal sphincs;
    LeanSphincsKeyVerifier internal adapter;

    function setUp() public {
        sphincs = new LeanSphincs();
        adapter = new LeanSphincsKeyVerifier(address(sphincs));
    }

    function blob() internal pure returns (bytes memory) {
        return bytes.concat(
            hex"81bb540acd7d0f1cbe22541a629baac7dfab8050723f30790d0a7f2f3896bea66adaf4420acd3c49b00dff131a580fd0"
            hex"0d0493f611eb6cf06db61a7fc5f756a0f7b86a5ad61718a69f8225bcea596a34af30715d222101af15148f97d33cace2"
            hex"4768468457bdb529759298924060f6c4c37f4b460913d2144f1f52e9e27f10d2225b5c56029064061900eb7ed0e61906"
            hex"89f2941e537be1557421d38e1ac0bd3da2403ad1962f8701b87197195ab657775d064127373460b06e37e1b1d4d7a058"
            hex"a3ceb0d80972a2850934d5ee90f95383fb59fb932600204f4f0901afb1de546b3e0e9f7daf792a428d764705439fc2be"
            hex"7c060496156d504afb852aaef5598335f6212d67d70d25389e7fa89fbd0d13e0795d55fcc32fd301db7f506f7a8e0027"
            hex"da11b1d8ed9c89700b60a8483c133b961fcc8ec14b2f8310ad98e9fb48726b75acff234a4e17ddfca2bcf6e4e2a7a28b"
            hex"42d36b284c511dac4a383ae6b7b1393122b3fd4512083d01ac71b857bb37f1ee38952c12bcb96ef23a45e53c4d8e1043"
            hex"719f20ff5bb05b4b558086e7313d19eca545f06657c5ba7f94495992d69e2b69b0c7f3915e8ad87b6bf5ab26255667fa"
            hex"1654be8ab67e955ba33e732daf324b78254306a8e3f54138955a7b3d83747fa25db065009c91a55e01dec00ca0dcaae4"
            hex"97a48306d2462bcdb3bc86ea62e117ec6a2281c0462c6c31b187b8ec71095d32c7ab72471bf64d24bfa53d8fdd86f242"
            hex"8c8dd20b40d33152203de7fc07218617e552e47a637a8308765bf316ef8753f24373d120c3cbb23eb740aadc4a310661"
            hex"72260d027d04dd9996f166696b77e77ba670454aed5ac1b68255f776001aec559c7360a09885f693798d4fb780d79bfc"
            hex"2db1f2ccfd19be7567b2aed918afe4a0189ad064ad6c1d73ea5bac70f712a0528a1e5e3133cd5435c2164b252ddb2698"
            hex"22a85111cf4c91ccd8dfb6d66d383741dc643047b086f2a37662a8d868a8485512702d95e8dd4e5c36b2d40f1f7388eb"
            hex"ac361f6be0881be2240bbd45a5ed438d0ba522b7578fcee6a8c9cf34cbc0fd87c931b7a706881b92c3f3e26967a171d7"
            hex"cfbc89813989e50cccb266a9282d89b1952604e6cc5a99ff587a33646df001d9279bd06c1183a6da8407909a635be6a6"
            hex"6d1bf071ba0b4bb2a2672d88b66b304cd476ed5166a4408b0e07133578b972897b306fed035c807e148e4f1d5308623a"
            hex"8cd8e95c85b44a9965ca87a3a05735be5748c4cc955bd873bf399912906ef9d5e18f8ba3a410f7b52cf50361b27f4c01"
            hex"a8d691e7491ccf13b5676488034cc22c7da57a0863f153df498345a145aa4c4c8b3c958b3ad481e223a2d62880ddeeb9"
            hex"5071faf2f39ccc947dd456c9b034a21b27c8af1d43fa5a4408475f649a0e8b9cf2f7e714ebe70a889697c532eaf32327"
            hex"5ff5874324e2cb54e0d667c94512271d72012191d0bf9849954e1cfa86b0e4a40840a8fecb20b6cc112efa06f6c050b3"
            hex"5fb2c5d89d51638ee3fa6ee4554ffa9265632c4733ed63878de9dd52bce34c2d5b060629c0c80bbb5d092cd045361236"
            hex"261eb270fc83f36e9fce630e9aa1a635c86fc719e4dae25a701e8c922ee5439a55a3b92e088c8a1b2c12443babe72946"
            hex"94a6389489733f0b687658ac0fadceb87146421becf58d905f13abe8fecb2498703e826b62095e3881125c22ee45633e"
            hex"1da10401945185854633cbab2f6ffdcae03a26e772010d0bd5f4608c7c9b0d2a76095bfc78faf6df498a704dc1dcd228"
            hex"0f1d01a32190d4013ffbb286e0f76c59d8e9f4bcfb1058458c543750e087617518b166810b2ff7964a3d7ff4cadb89fc"
            hex"73052f2f4681255bcb5ebf8a895ff847eae84d8eb2df0bc664a983903fd8210a6e5c6e9f7c8cc4ba333200d4e59265ea"
            hex"25b183b85cb485ca6e3a269930ba0c597d5cbd534028e545da93ce0ea8f9cff0a63cc9c664f5add60bcc3c90bb9adc24"
            hex"2bd5f96a9da5afa43be0b9e5e766eb12bf1dc0ad862286e9833c7713f5e2bf681344359d458cf9bb330b58a0cb22e8dc"
            hex"78c4573aebe7c1afbe3091db253f37088cbac0dcef769592b82a7e16679d554e2315d933015f795f50b2ad345492f5b2"
            hex"78c30a56f3cec78901e992d402f21af71c10e9afb56f98fb0a2728da15eb12a4dd345471d8c500c4009c53aa499f39f0"
            hex"20c258986e1f4206d395f0bdc207245d52a14ab4634737725e84573f569c0c5e12b6a91dac7984c24b7eeb1906acb69c"
            hex"5930ce9ab851985e894ac18847b951b94b6c1ad0a2b39c3c642ea43f72f1b635b5ec75204154991edaba329ddd95abf4"
            hex"8184aeb8a9ce78e66dede187b59378934791d4a49abb85ac55c803c70044bae1ce88e9133cc9b6cb6017ec701c02fc77"
            hex"069ace8a32ab4cfe6b4ef5ddf6f6de209de86c0ae5ff78471e90a618561f815c3e402f75e7e1560d088df1b34f6d2488"
            hex"a5b536ddf91f6bd5124b5a0a0823e57c7b716898391cd79c0db4f0b53dac5469aa7ae487575909aa7944b42e64fb4dc8"
            hex"f9db15ebee2427eb69fd8dc6130b4a5ec6f7b85e7e5ee3d7d6eea3008b72fbafb57beb1d700e18d43a5c7a3bca815da8"
            hex"6b0afb4bd80327c0aa0da0bdc78298aa8503e15c1fbfd6e3bcd2519f51c1f07b5c7c1ac70b694a082a2eb30972f4e03b"
            hex"81572a3e8fa8a03c404024d10f550b80d14f8b76951a947afd701d9fa0b5c41df24013138b88f6829e62f6285c124f34"
            hex"844d8eb9f6b70a7669b47d2ea42185613132c0d97c4e08b700f2b0d6d022572f709fe315cdc300a9f52c75f0173c2d14"
            hex"250def6d447496659d294d8f9088f7ee097b2358555b6cb24977e8aaecbb6b923a5d1f885d89b889991e01947e11a8bd"
            hex"224833b4729206fd8ddddc7d95305934e2e8a60a71ac359bdbe706cacce113214e9230fe6532d6a77ffed7056af2e46e"
            hex"804967b3f68e80017e5ba541768f782ac4375269366301b259339c416685c95a03a21b1e389f041808ea38ce9eae6a8d"
            hex"478bfab2da6c9174b7f9a6f29b9eca4d402321cbc8dd31bee0c1cc561a09c737bf5962e3b6914cc85c2631930af74b7c"
            hex"fbca42f2d452814ea54ceaccf3e458571b757cd4c84140f34d02043f95f9d43a437e64f70d9b2fc85f7f0cffc753587f"
            hex"42b1df797f1fbbf6f97e496d2e96e9bf6dd9fcf2bf2bd37ae54af55a0044d6387e477e00af2e877f4b04e15ab51c6276"
            hex"9d2a6466d457c08ceec2879dff3ec8d6a5e98d324acf7d268f68c48aad2004d70294d5f5080523359163157b2ec65c9d"
            hex"543899c1aefe9f3cefa55ecd871ce9151f47968e892908d720482dd863dd5a62ca66e3f19c303526fbd31e8aae5aa1a1"
            hex"bda06a8cd619356b7c443d5e109d429e5ddcf0166a594f0e8709b09ed993500a02d62358fbaec6f5fb620b5b9ada6d13"
            hex"c810fa987a882c5548890d16b945baaf3579c4d5c56c719fe07c04a72fe741fa09c9daa3af2667ec5e2ef36c11189d37"
            hex"2545a58819779c952f2139c08d3a6925cf9307f56abb6976ff8d92455fbdbdd32d295528e5f6ae8ea4ac57afc3075ac3"
            hex"32d9cb95ce89ac4927a9bbb97aa92ec47f9d3df1d34924a008d4f4b97818dba5adff6dfb16e3f9792fd448f723349549"
            hex"1dcfea1804f222e16a589a1331514d9a2e71c19c6f218e10cfd16a7b1d0304df2996e210c10f569ef34debef7bfd0c8c"
            hex"3634c1709097bf5c8934a95c0d935fd7ca4d8ed1af99a59a7a19b9aff7f7b9f3ba5f1c4eb5943e4c7a707069afc16f85"
            hex"645cce26cd5baf62a4e32689ce2686e4e4081f4877a862381b9f0e3721e4658e5717fdeae47bce6fe9418c0324ada0d5"
            hex"6ab504aee94dc508f49e164139d922353036689df7d411ba41af6c8e480c034d245c0670bee2787dcc237fc678a51c5a"
            hex"45d4800571ef472d643bd4abad67d4d647503183e01eea8fac63a06a34f532845e2013760539f375814bded71dfb29c0"
            hex"705982c3cebe35083018eef9e0e3c9248525b31a5f2280bab1eac1542dbd0a1b9db7a13985901a0487793ddfdecef26b"
            hex"9f7712a2aa8d6680a95e48b16029123904aa863a7bea7e3549e95cf7e93c97336d1475d94ed5e6105c7c123303771950"
            hex"d7b3f1dab44bc4f441e524f3e4bcb76dde1dd9bd8c21db7ab682a2151c1a97a3afe86ccdd833a9773439d3af38edb106"
            hex"e52413f1d4624551714b7e2e1c4b53629783baa054713f79a3afdd97164fb4e7c1fa20d62e8861d6a69aeedef4049787"
            hex"19df78c7eb06b61e91ba214744e26e83517e2a2e8d906852e65075d3035b99842f482306695cfaeae796b02f9cdd4d7e"
            hex"5a1d0826858b9fc2faef863580d7763c466f1f794e99fdb30bc23c37aa8334c80fc581c898789f29bc74ff67ed1d1d63"
            hex"3dcd32135df0b43458a44891d8798471743e30eb34bbdadf66a76d04542e9566221cce51eb304044dddcf67979418e0c"
            hex"e67e02786c4c0fafb78116c87e564a13218d126efd7045564f002ae3b3d6887b1c149cae0a844dd9b16285f50bd2769a"
            hex"5912309519ce77942aea84a7d78edfafd60c37f1381a661d959cd0bc9049b92043aa970cc64779d99e0295fc603321eb"
            hex"e6929f7ccf500000010638d6dc4d4f0abe652d9d334fe909c1bcb6ea5fa3c084209ed17640f3b1e561346eef1541a7d1"
            hex"0829476fd31304ecd7931993ff682aa0e3a75af5c5a092bc86b458ef62f86d6d1a89e2ca78af8d4b2be17df1721b2f37"
            hex"354114c70d6853e00f12a4961752fbe011b157d72454e7922225070333ce8e8f3763b9757bd5097bac405b0fdc8f648d"
            hex"21be40b66fc33fa400e6f5d4b25a9146dfc6467f873c92b05225b530d9e6cc035ecb73d35af22b24fd6f915c8f153162"
            hex"7e51345c0537aedebaa8e869e29989895816ce5a39ea6bb26da49b94a34589ff72e411c82d76b8ebacd3cdd745998b1a"
            hex"88f4798f9bb86f5acb78f22e7ba8bd1a70ac512db717e74013850537b2fa3b60fd0654b23b0ab08a3628b1ce70a4a1bf"
            hex"abedb8cab67fcd6308a9cab69fbd8fc16a2ad3f8c084a7c8b7846d15bf51ba50f32ac64c4423c454ea288c902b9dd0ea"
            hex"f89d0874887b0b1eb1b294571143d507093200f34360a011fd0f3a4df04fd47f301422b06127694623fa4a5d3bc9faaf"
            hex"0432b10104b7d76901714da989c4d3873c1642d75a81ca8973793c232a4c30080a97dda97039cc441d80dae5c90d4c7f"
            hex"e2766f927ed330897801a1e4aa990bc19a9cef0087707ce0f93fe5cfd466310677900016a1b898522526213147a5fbe9"
            hex"99fe587c6936788c4e39931b5b25ea2e4e03a97f29c7e4239a5e82ede4398893b18072a10969bd17100b7d31803bd62d"
            hex"a4a914a15475ba27ca15890ac8fe27be83ab222d8cdc130676111b7ffc8cd1dda647fc0b5e24ba82bf0a982ff1d3481b"
            hex"0505b3dae0e44ffb0fc35fcd74b266b29a870234dfad472a5c62716bf380beaa96f6b9157ed16e8c83dafb57df197e23"
            hex"481374b2dc285570ad0e56dbdb79d371be35c455067d639cec5fd1cb46d12297c558a8d431704240e6053db6276eb59a"
            hex"6a807a4bb19dc4005bd794db93db0adb947ddcd3dbd67d65c28cdfb206ab15b58b50a54e2356ff4cdf8f5bf55b4dd242"
            hex"0ef3244421e22ba6b963833d3edddabefca1f7e671edca113f54f85c0000031cbad72488f2de64bc790cce1f419af949"
            hex"4eaf0cd91c54e67b541037f5579538d6f2ff3a7300f4158c1142f25706a22f445cf2edd5261264f90d5248d1afcb0461"
            hex"53ef1fbfd8e7cd76fb02054b55b1386a04a49f0113a0a15833fbb76070dcd77508154fc159c9fc77f5c443c6729aea3b"
            hex"5c81cf672df50161e4f013cd172963bdf05a10cab88370240668f0560fadb8252fd64f69d06cd6f22fb0d612eaab6a2d"
            hex"3e8a2a54ddc87621fa548c62f27c5a8e57b8222552bf8d0c4b585d0ba65d8c4ed18247f67f5dae457404e62d3d08b79a"
            hex"88da4c44f8e960deb87f5dc286240dd75e6a7070dd29323105542b660592b8e05dd4997a16d53b11440623f2df14122a"
            hex"62a4bd05001aa0267bebc82bab34e47cfc5be5a332cc2d226deb9d78b1f366457605e178329d4e14ada78369f29cb92d"
            hex"01a4a1a8aad29aa38bba40016c0c73a0a5e3a0473a4afe967901da1fc39fbec9dc92ae598465c8fc2805832732a870f8"
            hex"80eaafe2856854a55f646cb4e6d2608dbd6ce8ff96a2bc2e1891a042a736a6743c70b4e95a912ac3a4afe1b256e407cf"
            hex"9897175acd550aebc9fca56677a19e9fe0e96ac1e6086b55e3186e2e9479c8a8342913e9a6d31671355c0293515e0808"
            hex"f59e091199f33ddbae51c52fae86cfd7d7d48cc4bdc2539da461093e5cc4c7f719b896098a11379487b15a1171b82821"
            hex"0840151142be3e2ccea1e7228e98db80ef21f2d918ac8316cb75361d9ed342b1ab9c88311e840d121ee63c3739817334"
            hex"0fc4b6eb7cc451b6cfecd384effd26b219d7ce6956a3103be76b806c3447d884995dedbaf7ec9947fa35614c51201dc5"
            hex"8a3d485c674d5e8f0b13169b7346d4a6d46c25a0e14f9d24641bcf0138ce42377516eb00e76cafdc40fd90c7ff930d68"
            hex"a19d7bdcd199925c2f7611de17d0d921aa33384dcdebb883789b547423a91b2b7094ffee9a99ec1d85979e6f7f4ae290"
            hex"73473c3c19035d9aece082557afd22a16b3f762046b19a58ffd0db70a48d15d93b42af0e054aefa5c273d866c9450a93"
            hex"2d88000004a08a00e62bb13c823d18cc57337d3e3b6c5207ed21d7a616e337236f65d86470fbcd2d133b452263ad7d25"
            hex"92049598bc50360be0d34919109c4ef926b2b5aaa1bd4a61760fad71a8fa036795eff9db3fd0863a683b0b9f7d9710b3"
            hex"e213e49b0ddc3a23af979d11fde41e474e822371b4b3a9acf9539f1ea54049d6931fcd2d884703654a8be9f323a8e0c9"
            hex"418966b8d4e0794c6917f9166989b72be184b36b568627dee989bda66f720323771437621d639d586dc6577d0b740308"
            hex"d651c15fb08458d6eaa81ea3d8c44f97ace57447116d147464888a10b82c323ab005c05c7b3395259bed52022693d211"
            hex"181e3854055bba57cfd405d04c7236d15580da1285c5701c6ac1a5d58f6e3f2467422dbc2818d059eda0062451131488"
            hex"e0ac351ef65d195baab88c0bf37aaeded915624bb4c8a33316620838486a8968d09e38e90551be6678fc77ee605929ee"
            hex"0691569a2745d5437a6c22f8f0105728d993c813a5cf778f32ddc564f897d9eb8ddf5d2986b277b9db0e116690bdb2fa"
            hex"08150587d9a66bdde354b0a31ae6d9ce3b000e38d021976ede37c4efc3f02f8b348923c2ea5f4ec5b094a7daca1795d4"
            hex"25a0ef0ee52f6a53352665f84fe9b51b14a54d6e03572e063f77b087bdde3efc9165e7112257b626e79cbc2ce9827032"
            hex"e41cff193954a759186f6a60c8f0991ea6b6c206b391391f9c071554b838ad48c4fc33d177c51d7ca2c440921e2f7bba"
            hex"7a22c04a99bb9311260f45e55b2980bb54473fb5f7b926dbf1236115efb7f9263454eb8d23e5e34ab006849ed93552c4"
            hex"7df004d0f6d60f12077d4673792bdfdf39e5ef7de06d5e93426996a6409d178f268e51827e0e44cad0fde66cd90d785b"
            hex"39f91abef0fb333ebb6073a17fbcfa9d7e426d18cfcf1f20972cab9f8f34d3382e4f0170bca253437fefbb2c3c82a338"
            hex"00bbc2adf4fd99133496a5b431686975a3db26dc7ff7b83334fed7b590723f1922a897708f2ea75acf2dce90cbd28bec"
            hex"819bb4161fdf8e1f1e20214d0a524104a206cc6f8611095ef32cc0c43c33a1d53ba9c1004c52ce98d830c7e24d5a8a98"
            hex"08b5da572df388b888653aef8a9bf9435c7b28e6e57601fdb85667aa016c6fa72cdae8d2489b5212572ba3310e6cfde9"
            hex"de58d47724eb5eb6c475ff6d351b47d546270afeaedea657542740251fe2a5b6f6a02611c792e8894e9b0f1fd1bf9db0"
            hex"13f837055da4b001fcdbd4273f580aaf93bf90f5ff593e17eb689a8d5c51942d4ab8ab93fab6e5589790bf5156d58106"
            hex"923142bab235f68d90277344b8114eed0a9b9f672129ce8d0b9541174fcf40447d9bac9078d17f9cee0e572f9b6c3dc5"
            hex"fe543cea5084d5bbefbaeec07c7761399041"
        );
    }

    function test_fixture_matches_upstream_key0() public pure {
        bytes memory b = blob();
        assertEq(b.length, 36 + 5646, "blob length");
        bytes memory pk = new bytes(36);
        for (uint256 i = 0; i < 36; i++) pk[i] = b[i];
        // P || root of upstream vector python_key0 (seed 0x09 * 32, standard profile).
        assertEq(
            pk,
            hex"81bb540acd7d0f1cbe22541a629baac7dfab8050723f30790d0a7f2f3896bea66adaf442",
            "public key"
        );
        assertEq(KEY_ID, keccak256(pk), "keyId");
    }

    function test_valid_signature() public view {
        (bool ok, bytes32 nextKey) = adapter.verify(KEY_ID, HASH, blob());
        assertTrue(ok, "valid signature");
        assertEq(nextKey, bytes32(0), "stateless scheme");
    }

    function test_flipped_signature_byte() public view {
        bytes memory bad = blob();
        bad[PK_LEN + 100] ^= 0x01;
        (bool ok, bytes32 nextKey) = adapter.verify(KEY_ID, HASH, bad);
        assertFalse(ok, "flipped signature byte");
        assertEq(nextKey, bytes32(0));
    }

    function test_different_hash() public view {
        (bool ok, bytes32 nextKey) = adapter.verify(KEY_ID, bytes32(uint256(HASH) ^ 1), blob());
        assertFalse(ok, "different hash");
        assertEq(nextKey, bytes32(0));
    }

    function test_wrong_key_id() public view {
        (bool ok, bytes32 nextKey) = adapter.verify(bytes32(uint256(KEY_ID) ^ 1), HASH, blob());
        assertFalse(ok, "wrong keyId");
        assertEq(nextKey, bytes32(0));
    }

    function test_truncated_blob() public view {
        bytes memory bad = blob();
        assembly {
            mstore(bad, sub(mload(bad), 1))
        }
        (bool ok, bytes32 nextKey) = adapter.verify(KEY_ID, HASH, bad);
        assertFalse(ok, "truncated blob");
        assertEq(nextKey, bytes32(0));
    }

    function test_empty_blob() public view {
        (bool ok, bytes32 nextKey) = adapter.verify(KEY_ID, HASH, hex"");
        assertFalse(ok, "empty blob");
        assertEq(nextKey, bytes32(0));
    }

    function test_constructor_rejects_address_with_no_code() public {
        vm.expectRevert(LeanSphincsKeyVerifier.EmptyVerifier.selector);
        new LeanSphincsKeyVerifier(address(0));
    }

    /// @dev Second call is warm: the adapter and the vendored verifier were touched by the first.
    function test_log_gas_and_sizes() public view {
        bytes memory b = blob();
        adapter.verify(KEY_ID, HASH, b);
        uint256 gasBefore = gasleft();
        adapter.verify(KEY_ID, HASH, b);
        uint256 used = gasBefore - gasleft();
        console2.log("adapter verify() gas (warm)", used);
        console2.log("signature blob bytes", b.length);
        console2.log("LeanSphincs runtime bytes", address(sphincs).code.length);
        console2.log("LeanSphincsKeyVerifier runtime bytes", address(adapter).code.length);
    }
}
