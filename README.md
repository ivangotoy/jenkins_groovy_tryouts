> 🏠 **Home:** [git.digtvbg.com/ivangotoy/jenkins_groovy_tryouts](https://git.digtvbg.com/ivangotoy/jenkins_groovy_tryouts)\
> 🔄 **Mirror:** [github.com/ivangotoy/jenkins_groovy_tryouts](https://github.com/ivangotoy/jenkins_groovy_tryouts) (read-only)

# jenkins_groovy_tryouts

Declarative Jenkins pipelines that built and deployed the tools and services in
my homelab. Jenkins is retired: the pipelines are kept as a reference and no
longer run.

## Pipelines

| File | What it does | Agent |
| --- | --- | --- |
| `pipeline_docker_images_deploy.groovy` | Builds all images from the `docker_images` repo with `docker buildx bake`, pushes them to the private registry and recreates the service containers | `ryzen9` |
| `pipeline_tools_build_deploy.groovy` | Builds pinned releases of UPX, GoReleaser and Trivy from source (x86-64-v3) and installs them on the agent | `ryzen9` |
| `pipeline_navidrome_build_deploy.groovy` | Builds a pinned Navidrome release and copies the binary to the router | `ryzen9` |
| `pipeline_feishin_build_deploy.groovy` | Builds Feishin installers for Linux and Windows and publishes them to a web server, keeping the last five builds | `ryzen9` |
| `pipeline_jenkins_plugins_update.groovy` | Pauses other jobs, waits for running builds, installs plugin updates and safe-restarts Jenkins when it installed any | `ALDERLAKE` |

## Using a pipeline

1. Install the plugins, add the shared library, create the credentials and
   the deploy user listed under [Requirements](#requirements).
2. Label an agent with the pipeline's label (`ryzen9` or `ALDERLAKE`), or
   change its `agent` line.
3. Create a *Pipeline* job. Under *Definition* choose *Pipeline script from
   SCM*, Git, this repository and branch `main`, and set *Script Path* to the
   pipeline file, for example `pipeline_feishin_build_deploy.groovy`.
4. Change the [settings](#settings) to your hosts and registry.
5. The plugin update job calls the Jenkins API. A job loaded from SCM runs in
   the Groovy sandbox, so approve the signatures it asks for under
   *Manage Jenkins » In-process Script Approval*, or paste the file into a
   *Pipeline script* job with *Use Groovy Sandbox* off.

## Settings

Each pipeline keeps its settings in the file itself, mostly in the
`environment` block. Change them in your copy before the first run.

| File | Setting | Meaning |
| --- | --- | --- |
| `pipeline_docker_images_deploy.groovy` | `services` | Containers recreated after the build: name, image, extra `docker run` flags, command |
| | `REGISTRY` | Registry the images are pushed to and the services are pulled from |
| | `SOURCE_REPO` | Git repository with the bake file |
| | `BUILDER` | Buildx builder, created on the first run |
| `pipeline_tools_build_deploy.groovy` | `Checkout` stage | Upstream repository, release tag and its commit of UPX, GoReleaser and Trivy |
| | `GOAMD64`, `GOFLAGS` | Go target level and build flags |
| `pipeline_navidrome_build_deploy.groovy` | `Checkout` stage | Upstream repository, release tag and its commit |
| | `GOAMD64`, `GOFLAGS` | Go target level and build flags |
| | `DEPLOY_TARGET` | rsync destination of the binary, `user@host:dir/` |
| `pipeline_feishin_build_deploy.groovy` | `Checkout` stage | Upstream repository, release tag and its commit |
| | `PUBLISH_HOST` | SSH destination of the web server, `user@host` |
| | `PUBLISH_DIR` | Directory the builds are published under |
| | `KEEP_BUILDS` | Number of builds kept; older ones are removed |
| every file | `agent { label ... }` | Agent label the pipeline runs on |

## Requirements

- Plugins: Pipeline, Pipeline: Groovy Libraries, Git, Timestamper, Workspace
  Cleanup, Credentials Binding.
- The tools, Navidrome and Feishin jobs load their checkout step
  (`pinnedCheckout`: one release tag, checked against its commit) from `vars/`
  of this repository as the shared library `jenkins_groovy_tryouts`: add it
  under *Manage Jenkins » System » Global Untrusted Pipeline Libraries* (Modern
  SCM, Git, this repository, default version `main`); the steps run in the
  Groovy sandbox, so it does not need to be trusted.
- Credentials: `gitea_jenkins_api_token` (secret text) and
  `docker_registry_digtvbg_5000_credentials` (username and password).
- The plugin update job calls the Jenkins API directly, so it has to run
  unsandboxed (or with the matching script approvals).
- Build agents need Docker with Buildx, Go, Node.js with pnpm, GNU make,
  CMake 3.13 or newer, a C++ compiler, `strip` (binutils) and `nproc` (UPX
  build), UPX, rsync, Git 2.31 or newer and SSH access to the deployment hosts.
- The Feishin job builds the Windows installer on Linux: electron-builder runs
  the NSIS installer under Wine to create the uninstaller, so that agent also
  needs `wine`.
- The Navidrome and Feishin jobs log in to the deployment hosts as the
  non-root user `jenkins-deploy`. It has to own the Navidrome target directory
  and `PUBLISH_DIR`, and the web server needs read access to `PUBLISH_DIR`; no
  root login or sudo is needed there.
- `make setup` in the Navidrome job downloads Go modules and npm packages and
  builds golangci-lint, so that agent needs network access during the build.
- The plugin update job skips updates that need a newer Jenkins core and fails
  when a plugin or one of its dependencies cannot be installed.
- The tools job installs into `/usr/local/bin` with `sudo`, so the agent user
  needs passwordless sudo for `install`.

## Tests

`tests/run.sh` runs every check without Jenkins and prints how many passed,
failed and were skipped; a test that lacks a tool it needs is skipped, not
passed. Every test needs `python3` to extract the steps and fails without it.

- `tests/check-sh-steps.sh`: extracts every `sh` step from the pipelines, with
  Groovy's string escapes applied, and checks it with `sh -n` and, when
  installed, `shellcheck -S warning`. Needs `python3`.
- `tests/t_feishin_retention.sh`: runs the Feishin `Publish` step in a
  throwaway container without network, as the deploy user, against hostile
  directory names and a symlink, and checks that only the oldest real builds are removed. Needs
  Docker and the image `ubuntu:24.04` (`JGT_TEST_IMAGE` picks another; it is
  never pulled).
- `tests/t_checkout_token.sh`: runs the `docker_images` checkout step against
  local Git HTTP stubs and checks that the token reaches the source repository
  but never the target of a redirect. Needs `git`, `python3` and the local
  ports 18081-18083.
- `tests/t_navidrome_deploy.sh`: runs the Navidrome `Deploy` step with a stub
  `rsync` and checks that it copies only the binary, without progress output.
- `tests/t_pinned_checkout.sh`: checks that every upstream checkout names a
  release tag and its commit, and runs `pinnedCheckout` against a local
  repository whose tag was moved. Needs `git`.
- `tests/t_trivy_version.sh`: runs the Trivy build step with stub `go`, `upx`
  and `sudo` and checks that the release tag is stamped into the binary and
  that a checkout not at a tag is refused. Needs `git`.

## License

GPL-3.0, see [LICENSE](LICENSE).
