# Mock for job J6 of SPECIFICATION.md - "correct a movement recorded by anyone".
# Not bound to any steps; it lives beside the specification so the test build never compiles it.
# The last two scenarios describe what Open question 1 says SHOULD happen. Today both plug-in
# steps run on Create only, so a corrected movement is neither re-validated nor reflected in the
# item's on-hand quantity - these scenarios would fail until that is decided and fixed.
@mda
Feature: Correcting a movement
    As a warehouse manager
    I want to fix a movement that was recorded wrongly
    So that the record matches what actually happened on the floor

    Scenario: A manager corrects a worker's movement
        Given I am a warehouse manager
        And a warehouse floor worker recorded a movement with the wrong reference number
        When I correct the reference number
        Then the movement shows the corrected reference number

    Scenario: Correcting a quantity moves the on-hand quantity by the difference
        Given I am a warehouse manager
        And an item has 20 on hand after an outbound movement of 5
        When I correct that movement's quantity to 8
        Then the item has 17 on hand

    Scenario: A correction cannot take out more than was on hand
        Given I am a warehouse manager
        And an item had 10 on hand before an outbound movement of 5
        When I correct that movement's quantity to 1000
        Then I am told there is not enough product in stock
        And the movement keeps its original quantity
