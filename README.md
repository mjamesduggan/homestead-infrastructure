# homestead-infrastructure

the platform layer of [homestead](https://github.com/mjamesduggan/homestead)'s cluster. [flux](https://fluxcd.io/) watches `main` and makes the cluster match: flux itself, storage, the load balancer, and a locked-down space for each app. the apps themselves live in [homestead-apps](https://github.com/mjamesduggan/homestead-apps).

homestead installs flux the first time. after that, merging a pr here is the deploy.

before the first deploy, do the one-time [secrets setup](docs/secrets.md).

## check your changes

all you need is docker:

```bash
bash scripts/validate.sh
```

every pr runs the same thing.

## more

- [how it's laid out](docs/layout.md)
- [tenants: giving an app its space](docs/tenants.md)
- [secrets](docs/secrets.md)
- what's next: [plans/app-layer.md](plans/app-layer.md)
