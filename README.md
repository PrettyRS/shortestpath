# Shortest Path

A RuneScape plugin that draws a collision- and transport-aware breadcrumb route to a destination selected on the world map. Other plugins can also use its routefinder and collision APIs.

API documentation is available at [j3.gg](https://j3.gg).

## Development

```sh
bash tools/check_lua.sh
python3 -B -m unittest discover -s tests/tools -p 'test_*.py'
```
