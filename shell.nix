{ pkgs ? import <unstable> {}}: with pkgs;

mkShell {
  buildInputs = [ zola nodejs pagefind ];
}
