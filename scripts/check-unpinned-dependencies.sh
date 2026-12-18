#!/bin/bash

# Check for unpinned dependencies in package.json, package-lock.json,
# Dockerfiles and Docker Compose files
set -e

check_package_json() {
  local filename="$1"
  
  if [[ ! -f "$filename" ]]; then
    echo "ERROR: File not found: $filename"
    return 1
  fi
  
  local unpinned_deps
  unpinned_deps=$(jq -r '
    (.dependencies // {}, .devDependencies // {}) |
    to_entries[] |
    select(.value | test("^[^0-9]")) |
    "\(.key): \(.value)"
  ' "$filename")
  
  if [[ -n "$unpinned_deps" ]]; then
    echo "ERROR: Unpinned dependencies found in $filename:"
    echo "$unpinned_deps"
    return 1
  fi
  
  return 0
}

check_package_lock_json() {
  local filename="$1"
  
  if [[ ! -f "$filename" ]]; then
    echo "ERROR: File not found: $filename"
    return 1
  fi
  
  local unpinned_deps
  unpinned_deps=$(jq -r '
    .packages."".dependencies // {}, .packages."".devDependencies // {} |
    to_entries[] |
    select(.value | test("^[^0-9]")) |
    "\(.key): \(.value)"
  ' "$filename")
  
  if [[ -n "$unpinned_deps" ]]; then
    echo "ERROR: Unpinned dependencies found in $filename:"
    echo "$unpinned_deps"
    return 1
  fi
  
  return 0
}

check_dockerfile() {
  local filename="$1"
  local failed=0
  local stages=()
  local line image stage

  while IFS= read -r line; do
    # Normalise: strip comments and leading "FROM" and any --platform flag
    line="${line%%#*}"
    if [[ ! "$line" =~ ^[[:space:]]*[Ff][Rr][Oo][Mm][[:space:]] ]]; then
      continue
    fi

    read -r -a parts <<< "$line"
    image=""
    stage=""
    for ((i = 1; i < ${#parts[@]}; i++)); do
      if [[ "${parts[$i]}" == --* ]]; then
        continue
      fi
      if [[ -z "$image" ]]; then
        image="${parts[$i]}"
      elif [[ "${parts[$i]}" =~ ^[Aa][Ss]$ ]]; then
        stage="${parts[$((i + 1))]}"
        break
      fi
    done

    if [[ "$image" == *'${'* || "$image" == *'$'* ]]; then
      echo "ERROR: $filename: FROM uses a build argument (Dependabot cannot see it): $image"
      failed=1
    elif [[ "$image" == "scratch" ]] || printf '%s\n' "${stages[@]}" | grep -qx -- "$image"; then
      : # scratch or an earlier build stage
    else
      local ref="${image%%@*}"
      local name_part="${ref##*/}"
      if [[ "$name_part" != *:* ]]; then
        echo "ERROR: $filename: FROM image has no tag: $image"
        failed=1
      elif [[ "${name_part##*:}" == "latest" ]]; then
        echo "ERROR: $filename: FROM image uses the latest tag: $image"
        failed=1
      fi
    fi

    if [[ -n "$stage" ]]; then
      stages+=("$stage")
    fi
  done < "$filename"

  return $failed
}

check_compose_file() {
  local filename="$1"
  local unpinned

  unpinned=$(grep -nE '^[[:space:]]*image:' "$filename" | grep -v '@sha256:' || true)

  if [[ -n "$unpinned" ]]; then
    echo "ERROR: Compose images without a sha256 digest found in $filename:"
    echo "$unpinned"
    return 1
  fi

  return 0
}

status=0

# Check both files
check_package_json "package.json" || status=1
check_package_lock_json "package-lock.json" || status=1

while IFS= read -r -d '' dockerfile; do
  check_dockerfile "$dockerfile" || status=1
done < <(find . -path ./node_modules -prune -o -type f \( -name 'Dockerfile' -o -name 'Dockerfile.*' -o -name '*.Dockerfile' \) -print0)

while IFS= read -r -d '' compose_file; do
  check_compose_file "$compose_file" || status=1
done < <(find . -path ./node_modules -prune -o -type f \( -name 'compose.yaml' -o -name 'compose.yml' -o -name 'compose.*.yaml' -o -name 'compose.*.yml' -o -name 'docker-compose*.yaml' -o -name 'docker-compose*.yml' \) -print0)

if [[ $status -ne 0 ]]; then
  exit 1
fi

echo "All dependencies are properly pinned."
exit 0
