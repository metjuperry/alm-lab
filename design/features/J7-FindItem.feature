# Mock for job J7 of SPECIFICATION.md - "find an item quickly on a shared device".
# Not bound to any steps; it lives beside the specification so the test build never compiles it.
@codeapp
Feature: Finding an item quickly
    As a warehouse floor worker
    I want to get to the item in front of me in a couple of taps
    So that recording what I did takes seconds, not minutes

    Scenario: An item is found by its SKU
        Given I am a warehouse floor worker
        And I have opened the warehouse picking app
        When I search for an item by its SKU
        Then that item is the one shown

    Scenario: An item at another site can still be found
        Given I am a warehouse floor worker
        And an item is stored at a site I do not work at
        When I search for that item
        Then I can open it

    Scenario: Tapping an item opens its details
        Given I am a warehouse floor worker
        And I have opened the warehouse picking app
        When I tap an item in the list
        Then I see its name, its SKU and how many are on hand
