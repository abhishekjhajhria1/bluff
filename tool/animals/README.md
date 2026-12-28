# The animals

Every model in `assets/models` is sculpted by the Python here, so there are no
source files from a 3D program to lose.

```sh
pip install numpy scikit-image pillow fast-simplification xatlas bpy
python3 build.py                 # everything, or name some: build.py tiger moon
python3 preview.py out.png tiger # look at one up close
python3 portraits.py             # the pictures in the menus
python3 icon.py                  # the app icon
```

- `sculpt.py`: shapes made of distance fields, turned into a mesh with colours,
  bones and weights, and written as GLB.
- `anatomy.py`: the body all animals share, its skeleton and its clothes.
- `species.py`: what makes each one a tiger, a panda or a crocodile.
- `props.py`: the table, chairs, moon, fish, throwables, mystery boxes, the
  little bits that fly about, and sky.

To add an animal: write it in `species.py`, build it, add it to `faces` in
`lib/player/catalog.dart`, and run `portraits.py`. All of them share one
skeleton, so `lib/stage/actor.dart` animates a new one without changes.
