# Mock for job J1 of SPECIFICATION.md - "maintain the catalogue of items".
# Not bound to any steps; it lives beside the specification so the test build never compiles it.
@mda
Feature: Maintaining the catalogue of items
    As a warehouse manager
    I want to add and correct the items we stock
    So that the catalogue says what we hold, where it belongs and what it costs

    Scenario: A new item is added to the catalogue
        Given I am a warehouse manager
        When I add an item with a name, a SKU and a category
        Then the item appears in the list of warehouse items
        And it starts with nothing on hand

    Scenario: An item cannot be saved without its SKU
        Given I am a warehouse manager
        When I add an item with a name but no SKU
        Then I am told the SKU is required
        And the item is not saved

    Scenario: The on-hand quantity cannot be typed in
        Given I am a warehouse manager
        And I have opened an item
        When I try to change how many are on hand
        Then the quantity only changes when a movement is recorded
