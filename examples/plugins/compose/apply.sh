# Brings the Docker Compose project in the checkout up to date, timing its work.
start() { printf '@menagerie {"start":"%s","name":"%s","kind":"%s"}\n' "$1" "$2" "$3"; }
stop() { printf '@menagerie {"stop":"%s"}\n' "$1"; }

start pull "Pull images" download
docker compose pull --quiet || exit 1
stop pull

start build "Build images" build
docker compose build --quiet || exit 1
stop build

start up "Start services" deploy
docker compose up --detach --remove-orphans || exit 1
stop up

start wait "Wait until healthy" check
docker compose up --detach --wait --wait-timeout 120 || exit 1
stop wait
