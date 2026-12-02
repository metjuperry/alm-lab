# Mock for job J8 of SPECIFICATION.md - "record stock going out, and be refused if there is not
# enough". Not bound to any steps; it lives beside the specification so the test build never
# compiles it. src/Tests.UI/Features/WarehousePicking.feature already exercises part of this job.
@codeapp
Feature: Recording stock going out
    As a warehouse floor worker
    I want to record what I took off the shelf
    So that the quantity on hand stays true, and I am stopped before promising stock we lack

    Scenario: Taking out what is there lowers the quantity on hand
        Given I am a warehouse floor worker
        And I have opened an item with 20 on hand
        When I record an outbound movement of 5
        Then the item has 15 on hand

    Scenario: Taking out more than is there is refused with both numbers
        Given I am a warehouse floor worker
        And I have opened an item with 3 on hand
        When I record an outbound movement of 10
        Then I am told "Not enough product in stock. Available: 3, requested: 10."
        And the item still has 3 on hand

    Scenario: Taking out exactly what is there empties the shelf
        Given I am a warehouse floor worker
        And I have opened an item with 4 on hand
        When I record an outbound movement of 4
        Then the item has 0 on hand
