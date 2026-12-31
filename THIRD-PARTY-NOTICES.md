# Third-Party Notices

The configuration in this repository is licensed under the MIT License; see [`LICENSE`](LICENSE).

## The template this repository started from (MIT)

The first commit (`3cf66aa`, 2025-09-11) was made from the `minimal` and `rich-demo` examples of
[`ryan4yin/nix-darwin-kickstarter`](https://github.com/ryan4yin/nix-darwin-kickstarter). The licence
below applies to the template text in every commit from that first commit up to and including
`aa6facd` (2026-12-27); those commits stay in the git history unchanged.

In `f4567e6` (2026-12-28) the template's files were removed (`modules/apps.nix`,
`modules/host-users.nix`, `modules/nix-core.nix`, `modules/system.nix`, its README and Justfiles)
and the configuration was reorganised into the modules under `macbook/modules/darwin/`.

What the present tree still has in common with the template is a small set of single settings:
option assignments such as `auto-optimise-store = false;`, whose text is fixed by the name of the
option and its value. They are not hidden. `scripts/check-upstream-lines.py` lists each of them in
`SETTING_LINES` (the entries marked `template`), compares every line of the tree with the first
commit after undoing differences in quoting and string splitting, and fails if any other line of
the first commit comes back. Run it to see the current count.

The template's notice, in full, for the history and for those settings:

```text
MIT License

Copyright (c) 2023 Ryan Yin

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
