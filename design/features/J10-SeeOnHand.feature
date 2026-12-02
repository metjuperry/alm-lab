# Mock for job J10 of SPECIFICATION.md - "see how many of an item are on hand before promising
# any". Not bound to any steps; it lives beside the specification so the test build never compiles it.
@codeapp
Feature: Seeing what is on hand
    As a warehouse floor worker
    I want the quantity I see to be the real one
    So that I never promise stock based on an old number

    Scenario: The item shows its quantity on hand
        Given I am a warehouse floor worker
        When I open an item
        Then I see how many are on hand

    Scenario: The quantity is current after a movement
        Given I am a warehouse floor worker
        And I have opened an item with 10 on hand
        When I record an outbound movement of 4
        Then I see 6 on hand without reloading the app

    Scenario: A movement recorded elsewhere is reflected
        Given I am a warehouse floor worker
        And I have opened an item with 10 on hand
        And a warehouse manager records an inbound movement of 5 for that item
        When I open the item again
        Then I see 15 on hand
