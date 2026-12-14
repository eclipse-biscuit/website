# C

The C version of Biscuit wraps the [Biscuit Rust library](https://github.com/eclipse-biscuit/biscuit-rust).
Its source code is in the `biscuit-capi` directory of the Biscuit Rust repository.

## Install

You can download pre-built packages and source code releases on the [Github releases page](https://github.com/eclipse-biscuit/biscuit-rust/releases) of the Biscuit Rust project.

If there is no release available for your platform, you can build one as follows:
- install [Rust](https://rustup.rs/)
- install [cargo-c](https://crates.io/crates/cargo-c)
- build the project: `cargo cinstall --release --prefix=/usr --destdir=./build`

This will create the following files in the `build/` directory:

```
.
└── usr
    ├── include
    │   └── biscuit_capi
    │       └── biscuit_auth.h
    └── lib
        ├── libbiscuit_auth.a
        ├── libbiscuit_auth.so -> libbiscuit_auth.so.7
        ├── libbiscuit_auth.so.7 -> libbiscuit_auth.so.7.0.1
        ├── libbiscuit_auth.so.7.0.1
        └── pkgconfig
            └── biscuit_capi.pc
```

## Create a root key

Keys are generated from a seed, which must come from a cryptographically secure random number
generator. The last argument selects the signature algorithm: `Ed25519`, `Secp256r1` or
`Secp384r1`.

```C
uint8_t *seed = <generated this from a CSPRNG>;

PrivateKey * root_kp = key_pair_new(seed, seed_len, Ed25519);
printf("key_pair creation error? %s\n", error_message());
PublicKey* root = key_pair_public(root_kp);
```

## Create a token

```C
BiscuitBuilder* b = biscuit_builder();
biscuit_builder_add_fact(b, "right(\"file1\", \"read\")");
Biscuit * biscuit = biscuit_builder_build(b, root_kp, seed, seed_len);
```

## Create an authorizer

```C
AuthorizerBuilder * ab = authorizer_builder();
authorizer_builder_add_check(ab, "check if right(\"efgh\")");
authorizer_builder_add_policy(ab, "allow if true");

// the authorizer builder is consumed by this call
Authorizer * authorizer = authorizer_builder_build(ab, b2);

if(!authorizer_authorize(authorizer)) {
    printf("authorizer error(code = %d): %s\n", error_kind(), error_message());

    if(error_kind() == LogicUnauthorized) {
        uint64_t error_count = error_check_count();
        printf("failed checks (%" PRIu64 "):\n", error_count);

        for(uint64_t i = 0; i < error_count; i++) {
            if(error_check_is_authorizer(i)) {
                uint64_t check_id = error_check_id(i);
                const char* rule = error_check_rule(i);

                printf("  Authorizer check %" PRIu64 ": %s\n", check_id, rule);
            } else {
                uint64_t check_id = error_check_id(i);
                uint64_t block_id = error_check_block_id(i);
                const char* rule = error_check_rule(i);
                printf("  Block %" PRIu64 ", check %" PRIu64 ": %s\n", block_id, check_id, rule);
            }

        }
    }
} else {
    printf("authorizer succeeded\n");
}
```

## Attenuate a token

```C
BlockBuilder* bb = create_block();
block_builder_add_check(bb, "check if operation(\"read\")");
block_builder_add_fact(bb, "hello(\"world\")");

uint8_t *seed2 = <generated this from a CSPRNG>;

PrivateKey * kp2 = key_pair_new(seed2, seed2_len, Ed25519);

Biscuit* b2 = biscuit_append_block(biscuit, bb, kp2);
```

## Serialize a token

```C
uint64_t size = biscuit_serialized_size(biscuit);
printf("serialized size: %" PRIu64 "\n", size);
uint8_t * buffer = malloc(size);
uint64_t written = biscuit_serialize(biscuit, buffer);
```

## Seal a token

A sealed token cannot be attenuated further.

```C
uint64_t size = biscuit_sealed_size(biscuit);
uint8_t * buffer = malloc(size);
uint64_t written = biscuit_serialize_sealed(biscuit, buffer);
```

## Reject revoked tokens

TODO

## Query data from the authorizer

TODO
