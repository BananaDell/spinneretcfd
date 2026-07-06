# Docker setup (Mac)

OpenFOAM's own download page recommends Docker for macOS specifically (there's
no native Mac build) — you're on the officially-supported path.

## 1. Install Docker Desktop

If you don't already have it: https://www.docker.com/products/docker-desktop/

## 2. Pull the exact image version this project targets

```bash
docker pull opencfd/openfoam-default:2312
```

This is OpenCFD's (ESI's) official image, published under their
`opencfd/openfoam-default` Docker Hub repository. Pinning the `2312` tag
specifically (not `latest`) matters here since the whole point of this
project is matching a specific version's dictionary syntax.

## 3. Apple Silicon (M1/M2/M3/M4) note

The official image may only publish `linux/amd64` manifests. On Apple
Silicon, force amd64 explicitly so Docker Desktop transparently emulates it
rather than failing to find a matching image:

```bash
docker run --platform linux/amd64 ...
```

This mesh is tiny (4,800–7,200 cells depending on which variant), so the
emulation performance penalty is irrelevant here — every case in this
project should run in well under a minute even under emulation. Don't worry
about it unless you later scale this up to a much larger mesh.

## 4. Start a container with this project mounted

From the folder that *contains* `spinneret_cfd/` (i.e. one level above it):

```bash
docker run --rm -it \
  --platform linux/amd64 \
  --user=1000:1000 \
  --volume="$(pwd):/home/openfoam/work" \
  --workdir=/home/openfoam/work/spinneret_cfd \
  opencfd/openfoam-default:2312 /bin/bash
```

- `--user=1000:1000` avoids files being written as root on your host
  filesystem (the image's default `openfoam` user is UID 1000).
- `--volume` mounts your project directory at `/home/openfoam/work` inside
  the container; `--workdir` drops you straight into `spinneret_cfd/`.
- `--rm` cleans up the container when you exit; nothing you did is lost
  since it all lives in the mounted volume on your actual Mac filesystem.

You should land directly at a bash prompt with the OpenFOAM environment
already sourced. Confirm with:

```bash
simpleFoam -help
rhoSimpleFoam -help
```

If either command isn't found, the image didn't auto-source its
environment for some reason — look for an `etc/bashrc` under `/usr/lib/
openfoam/` or `/opt/openfoam*` inside the container and `source` it
manually.

## 5. Install Gmsh inside the container

The OpenCFD image ships OpenFOAM itself, but not necessarily Gmsh. Check
first:

```bash
gmsh --version
```

If that fails:

```bash
apt-get update && apt-get install -y gmsh
```

(You may need to run this as root — the container's default user may not
have sudo. If `apt-get` refuses for permissions reasons, restart the
container without `--user=1000:1000` just for this one-time install step,
or install Gmsh once into a Docker image layer of your own via a small
`Dockerfile` `FROM opencfd/openfoam-default:2312` + `RUN apt-get install -y
gmsh`, then use that image instead.)

## 6. Running things non-interactively (optional)

Once you're comfortable with the interactive flow above, you can also run a
case's `Allrun` directly without an interactive shell:

```bash
docker run --rm \
  --platform linux/amd64 \
  --user=1000:1000 \
  --volume="$(pwd):/home/openfoam/work" \
  --workdir=/home/openfoam/work/spinneret_cfd/cases/templates/00_newtonian_baseline \
  opencfd/openfoam-default:2312 \
  bash -lc "./Allrun"
```

`bash -lc` runs it as a login shell, which is a safe way to make sure any
profile/environment sourcing the image relies on actually happens for a
one-off command like this.
