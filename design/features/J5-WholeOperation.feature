# Mock for job J5 of SPECIFICATION.md - "see the shape of the whole operation in one view".
# Not bound to any steps; it lives beside the specification so the test build never compiles it.
@mda
Feature: Seeing the whole operation at a glance
    As a warehouse manager
    I want one view that sums up every site
    So that I know where to look without opening each list

    Scenario: The dashboard is the first thing I see
        Given I am a warehouse manager
        When I open the warehouse app
        Then the dashboard is the first page in the navigation

    Scenario: The dashboard shows the three totals
        Given I am a warehouse manager
        When I open the dashboard
        Then I see how many items we stock
        And I see how many sites we have
        And I see how many items are low on stock

    Scenario: Low stock is marked on the dashboard too
        Given I am a warehouse manager
        And an item is at its reorder point
        When I open the dashboard
        Then that item's row is marked as low on stock
