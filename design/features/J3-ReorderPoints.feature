# Mock for job J3 of SPECIFICATION.md - "set the reorder point per item and see which items have
# reached it". Not bound to any steps; it lives beside the specification so the test build never
# compiles it.
@mda
Feature: Setting reorder points
    As a warehouse manager
    I want each item to carry the level at which it should be reordered
    So that items running low stand out before they run out

    Scenario: An item at its reorder point is marked as low
        Given I am a warehouse manager
        And an item has 10 on hand
        When I set its reorder point to 10
        Then the item is marked as low on stock in the list of warehouse items

    Scenario: An item above its reorder point is not marked
        Given I am a warehouse manager
        And an item has 50 on hand
        When I set its reorder point to 10
        Then the item is not marked as low on stock

    Scenario: An item without a reorder point falls back to the default
        Given I am a warehouse manager
        And an item has no reorder point and 8 on hand
        When I look at the list of warehouse items
        Then the item is marked as low on stock
