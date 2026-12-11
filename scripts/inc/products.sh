#!/usr/bin/env bash

# The products this server receives, one per line, from PRODUCTS in env/.env (separated by spaces or commas). A name is
# lowercase letters, digits and hyphens, starting with a letter; "observability" is this server's own.
read_products() {
  local raw name seen=" "
  if [[ ! -f env/.env ]]; then
    echo "Error: env/.env is missing; copy it from env/.env.example and set PRODUCTS" >&2
    return 1
  fi
  raw="$(sed -n 's/^PRODUCTS=//p' env/.env | tail -n 1 | tr -d "\"'" | tr ',' ' ')"
  if [[ -z "${raw// /}" ]]; then
    echo "Error: PRODUCTS in env/.env is empty; name at least one product" >&2
    return 1
  fi
  for name in $raw; do
    if [[ ! "$name" =~ ^[a-z][a-z0-9-]*$ || "$name" == observability ]]; then
      echo "Error: \"$name\" in PRODUCTS is not a product name (lowercase letters, digits and hyphens; not observability)" >&2
      return 1
    fi
    if [[ "$seen" == *" $name "* ]]; then
      echo "Error: \"$name\" appears twice in PRODUCTS" >&2
      return 1
    fi
    seen+="$name "
    echo "$name"
  done
}
