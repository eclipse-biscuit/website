# Rust

The Rust version of Biscuit can be found on [Github](https://github.com/eclipse-biscuit/biscuit-rust),
[crates.io](https://crates.io/crates/biscuit-auth) and on [docs.rs](https://docs.rs/biscuit-auth).

## Install

In `Cargo.toml`:

```toml
biscuit-auth = "7.0"
```

## Create a root key

```rust
use biscuit_auth::PrivateKey;

let root = PrivateKey::new();
let public_key = root.public();
```

`PrivateKey::new()` generates an Ed25519 key. ECDSA keys on the P-256 and P-384 curves are
supported as well:

```rust
use biscuit_auth::{Algorithm, PrivateKey};

let root = PrivateKey::new_with_algorithm(Algorithm::Secp384r1);
```

## Create a token

```rust

use biscuit_auth::{error, macros::*, Biscuit, PrivateKey};

fn create_token(root: &PrivateKey) -> Result<Biscuit, error::Token> {
    let user_id = "1234";
    // the authority block can be built from a datalog snippet
    // the snippet is parsed at compile-time, efficient building
    // code is generated
    let mut authority = biscuit!(
      r#"
      // parameters can directly reference in-scope variables
      user({user_id});

      // parameters can be manually supplied as well
      right({user_id}, "file1", {operation});
      "#,
      operation = "read",
    );

    // it is possible to modify a builder by adding a datalog snippet
    authority = biscuit_merge!(
      authority,
      r#"check if operation("read");"#
    );

    authority.build(root)
}
```

## Create an authorizer

```rust
use biscuit_auth::{builder_ext::AuthorizerExt, error, macros::*, Biscuit};

fn authorize(token: &Biscuit) -> Result<usize, error::Token> {
    let operation = "read";

    // same as the `biscuit!` macro. There is also a `authorizer_merge!`
    // macro for dynamic authorizer construction
    let mut authorizer = authorizer!(r#"operation({operation});"#)
        // register a fact containing the current time for TTL checks
        .time()
        // add a `allow if true;` policy
        // meaning that we are relying entirely on checks carried in the token itself
        .allow_all()
        .build(token)?;

    // store the authorization context
    println!("{}", authorizer.to_base64_snapshot()?);

    authorizer.authorize()
}
```

## Configure authorization limits

```rust
use biscuit_auth::{error, macros::*, AuthorizerLimits, Biscuit};
use std::time::Duration;

fn authorize_with_limits(token: &Biscuit) -> Result<usize, error::Token> {
    let mut authorizer = authorizer!(r#"allow if user($u);"#)
        .set_limits(AuthorizerLimits {
            max_facts: 100, // default: 1000
            max_iterations: 10, // default: 100
            max_steps: 500, // default: 1000
            max_time: Duration::from_millis(5), // default: 1ms
        })
        .build(token)?;

    authorizer.authorize()
}
```

Prefer the step limit to the time limit: it gives the same result on every run, while the time
limit depends on the machine and its load.

## Restrict which tokens are accepted

`DeserializationLimits` rejects tokens while they are parsed, based on their size, number of
blocks, signature algorithms or datalog contents, before any datalog evaluation happens.

```rust
use biscuit_auth::{error, Algorithm, Biscuit, DeserializationLimits, PublicKey};

fn parse(data: &str, root: PublicKey) -> Result<Biscuit, error::Token> {
    let mut limits = DeserializationLimits::allow_everything();
    limits.max_blocks = 4;
    limits.allowed_internal_signing_algorithms = Some([Algorithm::Ed25519].into());
    limits.authority.max_facts = 20;

    Biscuit::from_base64_with_limits(data, root, &limits)
}
```

`DeserializationLimits::allow_nothing()` is a starting point for allow-listing instead.
Limits can also be (de)serialized with the `serde-types` feature, to load them from a
configuration file.

The ephemeral keys generated when appending blocks are Ed25519 keys, whatever the algorithm of
the root key. When restricting `allowed_internal_signing_algorithms`, include `ed25519`
alongside the root key algorithm, or attenuated tokens will be rejected.

## Restore an authorizer (or an authorizer builder) from a snapshot

```rust
use biscuit_auth::{Authorizer, AuthorizerBuilder};

fn display(snapshot: &str) {
  // this contains only the authorizer block and can be used to authorize a token
  let authorizer_builder = AuthorizerBuilder::from_base64_snapshot(snapshot).unwrap();
  println!("{authorizer_builder}");

  // this contains the whole authorizer context and can only inspected and queried
  let authorizer = Authorizer::from_base64_snapshot(snapshot).unwrap();
  println!("{authorizer}");
}
```

## Attenuate a token

```rust
use biscuit_auth::{builder_ext::BuilderExt, error, macros::*, Biscuit};
use std::time::{Duration, SystemTime};

fn attenuate(token: &Biscuit) -> Result<Biscuit, error::Token> {
    let res = "file1";
    // same as `biscuit!` and `authorizer!`, a `block_merge!` macro is available
    let builder = block!(r#"check if resource({res});"#)
        .check_expiration_date(SystemTime::now() + Duration::from_secs(60));

    token.append(builder)
}
```

## Seal a token

```rust
let sealed_token = token.seal()?;
```

## Reject revoked tokens

The `Biscuit::revocation_identifiers` method returns the list of revocation identifiers as byte arrays.
Don't forget to parse them from a textual representation (hexadecimal) if you store them as text values (biscuit-cli displays revocation IDs as hexadecimal strings).

Do **not** compare base64-encoded values of revocation identifiers since canonicity is not guaranteed (different base64 encodings can map to the same revocation id).

```rust
let identifiers: Vec<Vec<u8>> = token.revocation_identifiers();
```

For tokens signed with ECDSA (P-256 or P-384), the list contains more identifiers than the
token has blocks. An ECDSA signature has two valid forms, and the list includes both: first one
identifier per block, then the alternate forms. Check every identifier against your revocation
list.

## Query data from the authorizer

The `Authorizer::query` method takes a rule as argument and extract the data from generated facts as tuples.

```rust
let res: Vec<(String, i64)> =
    authorizer.query("data($name, $id) <- user($name, $id)").unwrap();
```
