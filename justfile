set shell := ["bash", "-euo", "pipefail", "-c"]

contracts  := absolute_path("contracts")
generation := absolute_path("generation")
bindings   := absolute_path("bindings")

openapi_schema  := absolute_path(contracts / "openapi/openapi.yaml")
asyncapi_schema := absolute_path(contracts / "asyncapi/asyncapi.yaml")

bundles         := `mktemp -d`
openapi_bundle  := absolute_path(bundles / "openapi.yaml")
asyncapi_bundle := absolute_path(bundles / "asyncapi.yaml")

_default:
    @just --list --unsorted

# Generate all bindings & documentation
generate: clean schemas bundle go

# Generate OpenAPI schema
schemas:
  python3 {{generation / "schemas/generate_openapi.py"}} \
    "$(dirname {{openapi_schema}})/openapi_template.yaml" \
    {{openapi_schema}}

# Validate API contracts
validate:
    redocly lint {{openapi_schema}}
    asyncapi validate {{asyncapi_schema}}

# Bundle split contracts
bundle:
    mkdir -p {{bundles}}
    redocly bundle {{openapi_schema}} -o {{openapi_bundle}}
    asyncapi bundle {{asyncapi_schema}} -o {{asyncapi_bundle}}

# Remove generated bindings
clean:
    rm -f {{openapi_schema}}
    rm -rf {{bindings}}/go/{openapi,asyncapi,schemas}

# Generate Go bindings
go: go-openapi go-asyncapi go-schemas

# Generate Go OpenAPI bindings
go-openapi: bundle
    mkdir -p {{bindings}}/go/openapi
    (cd {{bindings}}/go && go install tool)
    ogen --target {{bindings}}/go/openapi \
         --package openapi \
         --clean \
         --config {{generation}}/go/ogen.yml \
         {{openapi_bundle}}

# Generate Go AsyncAPI bindings
go-asyncapi: bundle
    mkdir -p {{bindings}}/go/asyncapi
    (cd {{bindings}}/go && go install tool)
    go-asyncapi code {{asyncapi_bundle}} \
      --target-dir {{bindings}}/go/asyncapi/ \
      -M gitlab.com/AlexJarrah/echoes-api/bindings/go/asyncapi

# Generate Go schema constants
go-schemas: bundle
    mkdir -p {{bindings}}/go/schemas
    printf 'package schemas\n\nconst OpenAPI = `%s`\n' \
        "$(sed 's/`/`+"`"+`/g' {{openapi_bundle}})" \
        > {{bindings}}/go/schemas/openapi.go
    printf 'package schemas\n\nconst AsyncAPI = `%s`\n' \
        "$(sed 's/`/`+"`"+`/g' {{asyncapi_bundle}})" \
        > {{bindings}}/go/schemas/asyncapi.go
    gofmt -w {{bindings}}/go/schemas/*
