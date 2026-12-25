# Development

This page tells how to run the tests of the library, and what CI checks
at each push.

The tests use ExUnit and StreamData, with Mix:

```sh
mix deps.get
mix test --cover
mix format --check-formatted
```

The tests must cover all the lines of the code. The code of each example
of the README and of the pages of `docs/` has a test
(`test/boids_readme_test.exs`). The code of the tutorial
([`docs/tutorial.md`](tutorial.md)) comes from the chapters in
`examples/tutorial/`, which have their tests in the examples. A change
of a flow that has a specification changes the specification in the
same commit ([`docs/specs.md`](specs.md)).

CI (`.github/workflows/ci.yml`) runs for each push:

- the tests on Erlang/OTP 29;
- `rebar3 compile`, `rebar3 xref` and `rebar3 dialyzer`;
- the tests with [beam.com](https://github.com/sntran/BEAM.com) as the
  only tool;
- the tests of the examples, which start each game with the library of
  the same commit, so a change of the library that breaks a game fails
  CI (see
  [`examples/README.md`](https://github.com/sntran/boids/blob/main/examples/README.md));
- the format and the tests of the project of the tutorial
  (`examples/tutorial/penguin_trek`).

## Make a release

The version is in one place, `src/boids.app.src`: Mix and rebar3 read it
there. A test checks that the first part of the
[CHANGELOG](../CHANGELOG.md) and the lines of "Install" in the
[README](../README.md) are for that version.

1. Write the new version in `src/boids.app.src`, and its changes in the
   CHANGELOG. For a new minor version, change the lines of "Install" too.
2. Merge the change into `main`, and wait for a green CI.
3. Look at the files and the data of the package. This sends nothing:

   ```sh
   mix hex.build
   ```

4. Put the tag of the version on that commit. The links of HexDocs to the
   source use the tag:

   ```sh
   git tag v0.1.0
   git push origin v0.1.0
   ```

5. Send the package and its documentation to Hex. The command shows the
   package and asks before it sends:

   ```sh
   mix hex.publish
   ```
