# Manual acceptance test. Observe the rendered page on the Mac sending the keys.
Feature: Open Rexidian from the Mac where I am typing
  Background:
    Given the host Mac has Rexidian installed and both Macs load the shortcut
    And a fresh Rex tab has one focused shell in a folder containing only "Trip.md"
    And the note starts with "Harbor 17" and ends several screens later with "Dock 93"
    And no viewer is running in the session

  Scenario: Launch from an already connected Mac
    Given I am viewing the host's session on a second Mac with no copy of the note
    When I press Option-Command-M once on the second Mac
    Then exactly one pane opens to the right of the shell in the same tab
    And the focused picker lists "Trip.md"
    When I type "Trip" and press Enter without clicking
    Then I see the rendered heading "Harbor 17" beside the original shell

  Scenario: Choose the focused server folder
    Given another shell on the host has a different "Trip.md" headed "City 42"
    When I press Option-Command-M in the original shell from the second Mac
    And I choose "Trip.md"
    Then the second Mac shows "Harbor 17" and not "City 42"

  Scenario: Navigate and quit from the second Mac
    Given I opened "Trip.md" with the shortcut from the second Mac
    When I press "G" on that Mac
    Then I see "Dock 93" in the viewer
    When I press "g"
    Then I see "Harbor 17" again
    When I press "q"
    Then the original shell works in the same folder and received neither navigation key

  Scenario: Launch locally
    Given I am using the host Mac directly
    When I press Option-Command-M once
    Then the focused picker opens to the right of my shell
    When I choose "Trip.md"
    Then I see the rendered heading "Harbor 17" on the host Mac
