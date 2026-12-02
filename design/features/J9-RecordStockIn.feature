# Mock for job J9 of SPECIFICATION.md - "record stock coming in".
# Not bound to any steps; it lives beside the specification so the test build never compiles it.
@codeapp
Feature: Recording stock coming in
    As a warehouse floor worker
    I want to record goods as they arrive
    So that what we received can be promised straight away

    Scenario: Goods coming in raise the quantity on hand
        Given I am a warehouse floor worker
        And I have opened an item with 5 on hand
        When I record an inbound movement of 20
        Then the item has 25 on hand

    Scenario: Goods can arrive for an empty item
        Given I am a warehouse floor worker
        And I have opened an item with 0 on hand
        When I record an inbound movement of 12
        Then the item has 12 on hand

    Scenario: The movement date defaults to today
        Given I am a warehouse floor worker
        And I have opened an item
        When I start recording a movement
        Then the movement date is already set to today
