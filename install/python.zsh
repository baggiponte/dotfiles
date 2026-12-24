# +---------------------+
# | install python CLIs |
# +---------------------+

versions=(
	"3.15"
	"3.14"
	"3.13"
	"3.12"
	"3.11"
)

for version in "${versions[@]}"; do
	uv python install -- "$version" || true
done
