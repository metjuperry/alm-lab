# Mock for job J2 of SPECIFICATION.md - "maintain the list of sites, retiring one without losing
# its history". Not bound to any steps; it lives beside the specification so the test build never
# compiles it.
@mda
Feature: Maintaining the list of sites
    As a warehouse manager
    I want to add sites and retire the ones we stop using
    So that the list of sites is current without losing what happened at the old ones

    Scenario: A new site is added
        Given I am a warehouse manager
        When I add a site with a name, an address and a capacity
        Then the site appears in the list of warehouse locations

    Scenario: A retired site keeps its history
        Given I am a warehouse manager
        And a site still has items assigned to it
        When I retire the site
        Then the site is marked as no longer active
        And its items still show which site they belonged to

    Scenario: Only a manager can retire a site
        Given I am a warehouse floor worker
        When I open a site
        Then I cannot retire it
