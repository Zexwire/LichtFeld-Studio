# Docker images

The [Docker release workflow](../.github/workflows/build-docker.yml) builds
the application image on native AMD64 and ARM64 GitHub runners. Pulling a
multi-architecture tag selects the matching image automatically. CI builds
and verifies both platforms on pushes and pull requests; a published GitHub
release also pushes the images to Docker Hub.

The images contain LichtFeld Studio and its runtime dependencies. They use
CUDA 12.9.2 on AMD64 and CUDA 13.0.3 on ARM64, and build portable PTX for
compute capability 7.5 and newer. A compatible NVIDIA driver and Docker's
NVIDIA GPU support are required on the host. PTX is compiled for the GPU at
runtime, which can add time to the first launch.

The image build does not regenerate Python IDE type stubs, since that optional
step loads the CUDA extension and requires the host NVIDIA driver. It installs
the committed stubs instead.

## Publishing

Configure these GitHub repository settings before publishing a release:

- Actions variable `DOCKERHUB_IMAGE`, set to `<dockerhub-user>/<image-name>`.
- Actions secret `DOCKERHUB_USERNAME`.
- Actions secret `DOCKERHUB_TOKEN` with permission to push to that repository.

For each GitHub release, the workflow pushes platform-specific tags (`amd64`
and `arm64`, `latest-amd64` and `latest-arm64`, and release/commit tags with
an architecture suffix), then publishes multi-architecture manifests:

- `latest` for the newest release.
- The exact release tag (for example `v0.5.5`).
- `sha-<12-character-commit>` for the source commit used by the build.

## Pull and run

Run the published image directly; no helper script is required. The Docker
daemon automatically selects AMD64 or ARM64 for multi-architecture tags. From
the directory containing your dataset and desired outputs:

```sh
docker pull myaccount/lichtfeld-studio:latest
docker run --rm --gpus all \
  --user "$(id -u):$(id -g)" \
  --volume "$PWD:/data" \
  --workdir /data \
  myaccount/lichtfeld-studio:latest \
  --headless -d /data/dataset -o /data/output
```

Replace `myaccount/lichtfeld-studio` with the image name configured in
`DOCKERHUB_IMAGE`. To pin a release, replace `latest` with its exact tag (for
example `v0.5.5`). Files written under `/data` remain owned by the invoking
host user.

For an interactive shell, override the image entrypoint:

```sh
docker run --rm -it --gpus all \
  --user "$(id -u):$(id -g)" \
  --volume "$PWD:/data" \
  --workdir /data \
  --entrypoint /bin/bash \
  myaccount/lichtfeld-studio:latest
```

The image defaults to headless-friendly operation. GUI use requires a working
display connection and host graphics integration; forwarding an X11 display
over SSH may not provide a usable or accelerated Vulkan display.

## Development container

The [development Dockerfile](./Dockerfile) and
[Compose launcher](./run_docker.sh) remain available for building from a
mounted source checkout. This is separate from the published application
image:

```sh
/path/to/LichtFeld-Studio/docker/run_docker.sh -bu
```

Run this from the directory you want mounted at `/data`. The current working
directory at invocation time is mounted there; the repository is mounted
separately inside the container.
