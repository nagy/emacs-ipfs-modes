{
  description = "Decode and browse IPFS Content Identifiers from Emacs";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    # One formatter entry point: `nix fmt' formats every tracked file, and
    # the module adds the `checks.treefmt' gate.
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # The house Emacs package build, ERT run, lint gate and formatter.
    common.url = "github:nagy/common";

    # The detail-buffer library that `cid-mode` derives from.  It is not
    # in nixpkgs, so the package comes from its own flake; nixpkgs and the
    # house part follow ours, so both packages are built by one Emacs.
    emacs-list-mode = {
      url = "github:nagy/emacs-list-mode";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.common.follows = "common";
      inputs.flake-parts.follows = "flake-parts";
      inputs.treefmt-nix.follows = "treefmt-nix";
    };

    # Provides lib/git.nix with mkGitRepository, used to publish the
    # README screenshot as a git branch.  Not a flake itself, so it is
    # fetched as a plain source tree and imported directly.
    nur-packages = {
      url = "github:nagy/nur-packages";
      flake = false;
    };
  };

  outputs =
    inputs@{
      flake-parts,
      treefmt-nix,
      common,
      nur-packages,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        treefmt-nix.flakeModule
        common.flakeModules.treefmt
        common.flakeModules.emacs
      ];

      systems = [ "x86_64-linux" ];

      perSystem =
        {
          config,
          pkgs,
          system,
          ...
        }:
        let
          # README screenshot, built against the package under test.
          # `nurLib' comes from the nur-packages input rather than a
          # vendored copy; only the one file is needed.
          screenshot = pkgs.callPackage ./nix/emacs-screenshot.nix {
            cidModeEl = config.packages.cid-mode;
            nurLib = import "${nur-packages}/lib/git.nix" { inherit pkgs; };
          };
        in
        {
          # Version, description, licence, homepage and maintainers come
          # from the header of cid-mode.el, and the ERT suite under
          # `test/' runs inside the package build, so `checks.cid-mode'
          # keeps it in the gate.  `checks.lint' is package-lint and
          # checkdoc over the sources and the tests.
          nagy.emacs = {
            enable = true;
            src = ./.;
            name = "cid-mode";

            packageRequires = [
              pkgs.emacsPackages.magit-section
              inputs.emacs-list-mode.packages.${system}.default
            ];

            lint = {
              # `embark-cid-*` comes from another package by design.
              prefixes = [ "embark-cid" ];

              # package-lint assumes online ELPA, so two things have to be
              # arranged offline.  magit-section and list-mode are not in
              # the index the sandbox sees, so they need stub entries; the
              # stubs ride `package-initialize', which rebuilds its package
              # state on every call.  The deferred loads in the autoload
              # cookies must stay, so the eval-after-load warning is turned
              # off.
              extraEval = [
                "(advice-add (quote package-lint--check-eval-after-load) :override (lambda () nil))"
                ''
                  (advice-add (quote package-initialize) :after
                    (lambda (&rest _)
                      (dolist (spec (quote ((magit-section (4 7 0))
                                            (list-mode (0 2 0)))))
                        (let ((desc (package-desc-create :name (car spec) :version (cadr spec) :reqs nil :kind (quote single) :archive "stub" :summary "stub")))
                          (push (cons (car spec) (list desc)) package-alist)
                          (push (cons (car spec) (list desc)) package-archive-contents)))))''
              ];
            };

            # Emacs arrives with the part; nix is what regenerates the
            # lock file from inside the shell.
            devShell.extraPackages = [ pkgs.nix ];
          };

          packages = {
            # README screenshot, dual light/dark SVG (gitrepo is the
            # bare `.git' directory ready to push to the branch the
            # README links to — kept out of `checks` on purpose: it boots
            # Emacs under Xvfb, and the ERT suite already covers the
            # rendering code).
            screenshot = screenshot.svg;
            inherit (screenshot) gitrepo;
          };
        };
    };
}
