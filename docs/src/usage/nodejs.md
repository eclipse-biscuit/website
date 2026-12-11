# NodeJS

The NodeJS version of Biscuit can be found on [Github](https://github.com/eclipse-biscuit/biscuit-wasm),
and on [NPM](https://www.npmjs.com/package/@biscuit-auth/biscuit-wasm). It wraps the
[Biscuit Rust library](https://github.com/eclipse-biscuit/biscuit-rust) in WebAssembly, and it
is distributed as an EcmaScript module.

⚠️ support for WebAssembly modules in NodeJS is disabled by default and needs to be explicitly enabled with a command-line flag: `node --experimental-wasm-modules index.js`.


The methods that can fail (like `Authorizer.authorize()`) will throw an exception, containing a
copy of the [Rust library error](https://docs.rs/biscuit-auth/latest/biscuit_auth/error/enum.Token.html)
deserialized from JSON.

## Install

In `package.json`:

```json
{
    "dependencies": {
        "@biscuit-auth/biscuit-wasm": "0.7.0"
    }
}
```

⚠️ Due to some WASM-side dependencies, NodeJS versions before v19 require the following:

```js
import { webcrypto } from 'node:crypto';
globalThis.crypto = webcrypto;
```

## Create a root key

```javascript
import { PrivateKey } from '@biscuit-auth/biscuit-wasm';

const root = new PrivateKey();
const publicKey = root.getPublicKey();
```

`new PrivateKey()` generates an Ed25519 key. ECDSA keys on the P-256 and P-384 curves are
supported as well:

```javascript
import { PrivateKey, SignatureAlgorithm } from '@biscuit-auth/biscuit-wasm';

const root = new PrivateKey(SignatureAlgorithm.Secp384r1);
```

## Create a token

```javascript
import { biscuit, fact, PrivateKey } from '@biscuit-auth/biscuit-wasm';

const userId = "1234";
// a token can be created from a datalog snippet
const builder = biscuit`
  user(${userId});
  check if resource("file1");
`;

// facts, checks and rules can be added one by one on an existing builder.
for (let right of ["read", "write"]) {
    builder.addFact(fact`right(${right})`);
}

const privateKey = PrivateKey.fromString("<private key>");
const token = builder.build(privateKey);
console.log(token.toBase64());
```

## Authorize a token

```javascript
import { authorizer, Biscuit, PublicKey } from '@biscuit-auth/biscuit-wasm';

const publicKey = PublicKey.fromString("<public key>");
const token = Biscuit.fromBase64("<base64 string>", publicKey);

const userId = "1234";
const auth = authorizer`
  resource("file1");
  operation("read");
  allow if user(${userId}), right("read");
`.buildAuthenticated(token);

// returns the index of the matched policy. Here there is only one policy,
// so the value will be `0`
const acceptedPolicy = auth.authorize();
```

The authorization process is restricted to protect from DoS attacks. The restrictions can be
configured, either on the authorizer builder with `setLimits()`, or when authorizing:

```javascript
const acceptedPolicyCustomLimits = auth.authorizeWithLimits({
  max_facts: 100, // default: 1000
  max_iterations: 10, // default: 100
  max_steps: 500, // default: 1000
  max_time_micro: 5000 // default: 20000 (20ms)
});
```

Prefer the step limit to the time limit: it gives the same result on every run, while the time
limit depends on the machine and its load.

## Restrict which tokens are accepted

Deserialization limits reject tokens while they are parsed, based on their size, number of
blocks, signature algorithms or datalog contents, before any datalog evaluation happens.
Limits left out of the object are not enforced: `{}` accepts every token.

```javascript
import { Biscuit, PublicKey } from '@biscuit-auth/biscuit-wasm';

const publicKey = PublicKey.fromString("<public key>");
const token = Biscuit.fromBase64WithLimits("<base64 string>", publicKey, {
  max_blocks: 4,
  allowed_internal_signing_algorithms: ["ed25519"],
  authority: { max_facts: 20 },
});
```

`Biscuit.fromBytesWithLimits`, `Biscuit.fromBase64WithProviderAndLimits` and
`Biscuit.fromBytesWithProviderAndLimits` take the same limits object.

The ephemeral keys generated when appending blocks are Ed25519 keys, whatever the algorithm of
the root key. When restricting `allowed_internal_signing_algorithms`, include `ed25519`
alongside the root key algorithm, or attenuated tokens will be rejected.

Errors thrown by the library (including limit violations) use the JSON encoding of the Rust
errors: variant names are `snake_case`, enums with data have `type` and `value` fields,
and enums without data are plain strings:

```javascript
{ type: "format", value: { type: "token_limit", value: "too_many_blocks" } }
```

## Attenuate a token

```javascript
import { block, Biscuit, PublicKey } from '@biscuit-auth/biscuit-wasm';

const publicKey = PublicKey.fromString("<public key>");
const token = Biscuit.fromBase64("<base64 string>", publicKey);

// restrict to read only
const attenuatedToken = token.appendBlock(block`check if operation("read")`);
console.log(attenuatedToken.toBase64());
```

## Seal a token

A sealed token cannot be attenuated further.

```javascript
import { Biscuit, PublicKey } from '@biscuit-auth/biscuit-wasm';

const publicKey = PublicKey.fromString("<public key>");
const token = Biscuit.fromBase64("<base64 string>", publicKey);

const sealedToken = token.sealToken();
```

## Reject revoked tokens


```javascript
import { Biscuit, PublicKey } from '@biscuit-auth/biscuit-wasm';

const publicKey = PublicKey.fromString("<public key>");
const token = Biscuit.fromBase64("<base64 string>", publicKey);

// revocationIds is a list of hex-encoded revocation identifiers,
// one per block
const revocationIds = token.getRevocationIdentifiers();

if (containsRevokedIds(revocationIds)) {
    // trigger an error
}
```

For tokens signed with ECDSA (P-256 or P-384), the list contains more identifiers than the
token has blocks. An ECDSA signature has two valid forms, and the list includes both: first one
identifier per block, then the alternate forms. Check every identifier against your revocation
list.

## Query data from the authorizer

```javascript
import { authorizer, rule, Biscuit, PublicKey } from '@biscuit-auth/biscuit-wasm';

const publicKey = PublicKey.fromString("<public key>");
const token = Biscuit.fromBase64("<base64 string>", publicKey);

const userId = "1234";
const auth = authorizer`
  resource("file1");
  operation("read");
  allow if user(${userId}), right("read");
`.buildAuthenticated(token);

// returns the index of the matched policy. Here there is only one policy,
// so the value will be `0`
const acceptedPolicy = auth.authorize();

const results = auth.query(rule`u($id) <- user($id)`);
console.log(results.map(fact => fact.toString()));
```

## Using biscuit with [express](https://expressjs.com)

[Express](https://expressjs.com) is a popular web framework for NodeJS. `biscuit-wasm` provides support for express through a dedicated [middleware](https://expressjs.com/en/guide/using-middleware.html).

Here is a minimal example of an application exposing a single `/protected/:dog` endpoint, and requiring a token with a corresponding `right()` fact.

Calling `middleware` with an options object provides a middleware builder, which takes either an authorizer or a function building an authorizer from a request, and returns an actual middleware. This middleware generates an authorizer from the options and the builder, runs the authorization process and either aborts the request if authorization fails or passes control over to the endpoint handler if authorization succeeds.

```javascript
import express from 'express';
import { authorizer, middleware, Biscuit, PublicKey } from '@biscuit-auth/biscuit-wasm';

const app = express();
const port = 3000;

const p = middleware({
  publicKey: PublicKey.fromString("<public key>"),
  fallbackAuthorizer: req => authorizer`time(${new Date()});`
});

app.get(
  "/protected/:dog",
  p((req) => authorizer`resource(${req.params.dog});
                        action("read");
                        allow if right(${req.params.dog}, "read");`),
  (req, res) => {
    // results of the authorization process are added to the `req` object
    const {token, authorizer, result} = req.biscuit;
    res.send("Hello!");
  }
)
```

### Middleware configuration

The middleware takes an options object. All its fields are optional except `publicKey`:

- `publicKey`: the public key used to verify token signatures;
- `priorityAuthorizer`: either an authorizer or a function building an authorizer from a request. Policies from the priority authorizer are matched before the endpoint policies and the fallback authorizer policies;
- `fallbackAuthorizer`: either an authorizer or a function building an authorizer from a request. Policies from the fallback authorizer are matched after the priority authorizer policies and the endpoint policies;
- `tokenExtractor`: a function extracting the token string from a request. The default extractor expects the request to carry an authorization header with the `Bearer` auth scheme (ie an `Authorization:` header starting with `Bearer ` and then the biscuit token);
- `tokenParser`: a function parsing and verifying the token. By default it parses the token from a URL-safe base64 string.
- `onError`: an error handler. By default, it prints the error to stderr and returns an HTTP error (401 if the token is missing, 403 if it cannot be parsed, verified or authorized)
