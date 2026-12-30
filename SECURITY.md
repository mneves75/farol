# Security policy

## Report a concern privately

Use **Security → Report a vulnerability** in this repository to [submit a private report](https://github.com/mneves75/farol/security/advisories/new). If the form is unavailable, ask a maintainer for a private contact channel without describing the issue. Keep the details out of public issues, discussions and pull requests.

Include the affected commit, macOS build, operating mode, relevant account role, expected behavior and what happened. Describe the impact and any observations you can share using synthetic data. A short redacted example is enough to start. Never send credentials, signing material, recovery keys, raw logs, databases, archives or private source bundles.

## Trust boundaries

- **Rehearsal** runs under one macOS account. Any process with that user ID can administer the rehearsal. Use a disposable workspace and reviewed inputs.
- **System mode** separates the coordinator, worker, client and observer. All clients using the same account share an identity, even with different SSH keys. One installation serves a single trust domain.
- **Native Swift jobs** have the worker account's access to files and networks. Review the source before approval. A matching artifact proves that the expected bytes were returned. It cannot establish that the program performed the claimed work.

If you suspect an incident on your own installation, pause admission, preserve evidence privately and follow the [operations guide](docs/OPERATIONS.md). Reconcile uncertain work before retrying it. See [deployment](docs/DEPLOY.md) for release verification and [adapter qualification](docs/ADAPTERS.md) for optional runtimes.
