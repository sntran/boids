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

A release is a commit of `main` with a new version. The version is in one
place, `src/boids.app.src`: Mix and rebar3 read it there.

1. Write the changes in the [CHANGELOG](../CHANGELOG.md). Between two
   releases, they are in a first part with the name `Unreleased`.
2. For the release, write the new version in `src/boids.app.src`, and give
   the part `Unreleased` the name of that version. For a new minor
   version, change the lines of "Install" in the [README](../README.md)
   too. The tests check that the CHANGELOG and the README are for the
   version.
3. Look at the files and the data of the package. This sends nothing:

   ```sh
   mix hex.build
   ```

4. Merge the change into `main`. When all the jobs of CI are green, the
   job "Release on Hex" puts the tag of the version (`v0.1.0`) on the
   commit, and publishes the package and its documentation. If the job
   fails, run it again: it continues from the tag. When Hex has the
   version of `main`, there is no release.

You can remove or change a version on Hex only in the first hour after its
publication.

The job has no key. It works with two settings, which an owner makes one
time:

- **On GitHub:** Settings, Environments, an environment with the name
  `release`. Its deployment branches are only `main`, so a workflow of
  another branch cannot publish. With "Required reviewers", each release
  waits until a person approves it.
- **On Hex:** Settings, Workload identities of
  [the package](https://hex.pm/packages/boids), a workload identity with
  the repository owner `sntran`, the repository `boids`, the workflow
  `ci.yml` and the environment `release`.
