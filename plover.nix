{
  buildPythonPackage,
  fetchPypi,
  inputs,
  lib,
  pkgs,
  stdenvNoCC,
  qt6,
  writeShellScriptBin,

  # build-system
  setuptools,

  # dependencies
  appdirs,
  babel,
  certifi,
  cmarkgfm,
  evdev,
  hidapi,
  jaraco-text,
  platformdirs,
  psutil,
  pyside6,
  pyserial,
  requests-futures,
  packaging,
  pkginfo,
  pygments,
  readme-renderer,
  requests-cache,
  xlib,
  xkbcommon,
  wcwidth,

  # darwin
  appnope,
  pyobjc-core,
  pyobjc-framework-Cocoa,
  pyobjc-framework-Quartz,
}:
let
  # For stale packages:
  pkg-resources = buildPythonPackage {
    pname = "pkg-resources";
    version = "80.9.0";
    pyproject = false;
    src = fetchPypi {
      pname = "setuptools";
      version = "80.9.0";
      hash = "sha256-82tHQC7N52jb+vxG6OQge0NgxlTx87uER18KKGKPsZw=";
    };
    installPhase = ''
      runHook preInstall
      mkdir -p "$out/${pkgs.python3.sitePackages}"
      cp -r pkg_resources "$out/${pkgs.python3.sitePackages}/"
      runHook postInstall
    '';
    # setuptools 80.9.0 de-vendored pkg_resources; these are its real runtime imports.
    dependencies = [
      packaging
      jaraco-text
      platformdirs
    ];
  };

  # readme-renderer>=45 renders Markdown with comrak, whose Python bindings nixpkgs lacks
  readme-renderer-44 = readme-renderer.overridePythonAttrs {
    version = "44.0";
    src = fetchPypi {
      pname = "readme_renderer";
      version = "44.0";
      hash = "sha256-hxIDTqu/poBcrPFAK07rKnMCj3LRFm1vXLf5wEfF0eE=";
    };
    # nixpkgs' `postPatch` edits a comrak test that readme-renderer-44 no longer have
    postPatch = "";
    # Tests fail against nixpkgs' cmarkgfm and Python 3.14
    doCheck = false;
  };

  # python-hidraw does not use hidapi by default
  # even though the documentation says that it should
  hidapi-hidraw = hidapi.overrideAttrs (old: {
    env = old.env // {
      HIDAPI_WITH_HIDRAW = true;
    };
  });
  plover-stroke = buildPythonPackage {
    pname = "plover_stroke";
    version = "0-unstable-main"; # bypass `pythonMetadataCheckHook`
    src = inputs.plover-stroke;
    pyproject = true;
    build-system = [ setuptools ];
  };
  rtf-tokenize = buildPythonPackage {
    pname = "rtf_tokenize";
    version = "0-unstable-main"; # bypass `pythonMetadataCheckHook`
    src = inputs.rtf-tokenize;
    pyproject = true;
    build-system = [ setuptools ];
  };
  # Matches missing pyside6-uic and pyside6-rcc implementations
  # https://github.com/NixOS/nixpkgs/issues/277849
  # https://github.com/NixOS/nixpkgs/blob/0ab0fd44102fd7259708584c6eafb78b1aeee0d3/pkgs/development/python-modules/openusd/default.nix#L44-L50
  # https://code.qt.io/cgit/pyside/pyside-setup.git/tree/sources/pyside-tools/pyside_tool.py?id=9b310d4c0654a244147766e382834b5e8bdeb762#n90
  pyside-tools-uic = writeShellScriptBin "pyside6-uic" ''
    exec ${qt6.qtbase}/libexec/uic -g python "$@"
  '';
  pyside-tools-rcc = writeShellScriptBin "pyside6-rcc" ''
    exec ${qt6.qtbase}/libexec/rcc -g python "$@"
  '';
in
buildPythonPackage {
  pname = "plover";
  version = "0-unstable-main"; # bypass `pythonMetadataCheckHook`
  src = inputs.plover;
  pyproject = true;
  build-system = [ setuptools ];

  nativeBuildInputs = [
    qt6.qtbase
    qt6.wrapQtAppsHook
  ];

  buildInputs = [
    qt6.qtsvg # required for rendering icons
  ]
  ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    qt6.qtwayland
  ];

  # Other Plover plugins can depend on `plover_build_utils/setup.py`, so:
  propagatedNativeBuildInputs = [
    pyside-tools-uic
    pyside-tools-rcc
  ];

  dependencies = [
    babel
    hidapi-hidraw
    pyside6
    xlib
    pyserial
    appdirs
    wcwidth
    setuptools
    pkg-resources # for stale packages (TODO: delete it)
    certifi
    packaging
    pkginfo
    pygments
    readme-renderer-44
    cmarkgfm
    requests-cache
    requests-futures
    plover-stroke
    psutil
    rtf-tokenize
    xkbcommon
  ]
  ++ lib.optionals stdenvNoCC.hostPlatform.isLinux [
    evdev
  ]
  ++ lib.optionals stdenvNoCC.hostPlatform.isDarwin [
    appnope
    pyobjc-core
    pyobjc-framework-Cocoa
    pyobjc-framework-Quartz
  ];

  pythonImportsCheck = [
    "plover"
    "plover.assets"
    "plover.command"
    "plover.dictionary"
    "plover.gui_none"
    "plover.gui_qt"
    "plover.gui_qt.resources"
    "plover.machine"
    "plover.machine.keyboard_capture"
    "plover.macro"
    "plover.messages"
    "plover.messages.es.LC_MESSAGES"
    "plover.messages.fr.LC_MESSAGES"
    "plover.messages.it.LC_MESSAGES"
    "plover.messages.nl.LC_MESSAGES"
    "plover.messages.zh_TW.LC_MESSAGES"
    "plover.meta"
    "plover.oslayer"
    "plover.oslayer.linux"
    "plover.oslayer.osx"
    "plover.oslayer.windows"
    "plover.output"
    "plover.plugins_manager"
    "plover.scripts"
    "plover.system"
    "plover_build_utils"
  ];

  # plover requires xkbcommon<1.1, but nixpkgs has 1.5.1
  # plover requires PySide6>=6.12.0, but nixpkgs has 6.11.1
  postPatch = ''
    substituteInPlace "reqs/dist.txt" --replace-fail "xkbcommon<1.1;" "xkbcommon<=1.5.1;"
    substituteInPlace "pyproject.toml" --replace-fail '"PySide6>=6.12.0"' '"PySide6"'
  '';

  postInstall =
    lib.optionalString stdenvNoCC.hostPlatform.isLinux ''
      mkdir -p $out/share/icons/hicolor/128x128/apps
      cp $src/plover/assets/plover.png $out/share/icons/hicolor/128x128/apps/plover.png
      mkdir -p $out/share/applications
      cp $src/linux/plover.desktop $out/share/applications/plover.desktop
      substituteInPlace "$out/share/applications/plover.desktop" \
        --replace-fail "Exec=plover" "Exec=$out/bin/plover"
    ''
    + lib.optionalString stdenvNoCC.hostPlatform.isDarwin ''
      APP_DIR="$out/Applications/Plover.app/Contents"
      mkdir -p $APP_DIR
      # TODO: Replace $year
      cp $src/osx/app_resources/Info.plist $APP_DIR/Info.plist
      mkdir -p $APP_DIR/Resources
      cp $src/osx/app_resources/plover.icns $APP_DIR/Resources/plover.icns
      mkdir -p $APP_DIR/MacOS
      makeWrapper "$out/bin/plover" "$APP_DIR/MacOS/Plover"
    '';

  # See: https://github.com/NixOS/nixpkgs/blob/master/doc/languages-frameworks/qt.section.md
  dontWrapQtApps = true;
  preFixup = ''
    wrapQtApp "$out/bin/plover"
  '';
}
