import Testing

@testable import Menagerie

@Test func flakeFiltersPartitionDirectInputs() {
  let inputs = ["nixpkgs", "home-manager", "homebrew-core", "brew-src", "nix-homebrew"]
  typealias Filter = FlakePanel.Filter
  #expect(inputs.filter(Filter.all.includes) == inputs)
  #expect(inputs.filter(Filter.nix.includes) == ["nixpkgs", "home-manager"])
  #expect(inputs.filter(Filter.brew.includes) == ["homebrew-core", "brew-src", "nix-homebrew"])
}
