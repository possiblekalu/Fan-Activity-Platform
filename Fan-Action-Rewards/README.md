# Fan Rewards Platform

A decentralized smart contract system built on the Stacks blockchain that enables artists to incentivize fan engagement through STX token rewards.

## Overview

The Fan Rewards Platform allows artists to create reward campaigns for fan activities such as social media engagement, streaming, and event participation. Fans earn STX tokens for verified participation in these campaigns, creating a direct connection between artists and their supporters.

## Features

### For Artists
- Create and manage artist profiles with display name and music genre
- Launch reward campaigns with customizable parameters
- Set automatic or manual verification for fan activities
- Terminate campaigns early and receive refunds for unused rewards
- Track total campaigns created and rewards distributed

### For Fans
- Create fan profiles with unique handles
- Participate in multiple campaigns simultaneously
- Earn STX tokens for verified activities
- Build trust scores through consistent participation
- Track total activities completed and tokens accumulated

### For Platform Administrators
- Grant verification status to artists
- Adjust platform commission rates
- Withdraw accumulated platform revenue
- Monitor platform-wide metrics

## Contract Architecture

### Data Structures

#### Artist Profiles
- Display name and music genre
- Verification status
- Campaign and reward statistics
- Join date

#### Fan Profiles
- User handle
- Activity and token statistics
- Trust score for reputation
- Join date

#### Reward Campaigns
- Campaign details and requirements
- Reward amount per activity
- Budget and balance tracking
- Duration and expiration
- Verification requirements

#### Activity Records
- Participant submissions per campaign
- Token distribution tracking
- Verification status

## Public Functions

### Profile Management

**create-artist-profile**
```clarity
(create-artist-profile (display-name (string-ascii 64)) (music-genre (string-ascii 32)))
```
Creates a new artist profile. Each wallet can only create one profile.

**create-fan-profile**
```clarity
(create-fan-profile (user-handle (string-ascii 32)))
```
Creates a new fan profile. Each wallet can only create one profile.

### Campaign Management

**launch-reward-campaign**
```clarity
(launch-reward-campaign 
    (campaign-name (string-ascii 128))
    (campaign-details (string-ascii 256))
    (activity-category (string-ascii 32))
    (tokens-per-activity uint)
    (duration-in-blocks uint)
    (max-activities-per-participant uint)
    (requires-manual-verification bool))
```
Creates a new reward campaign. Requires STX deposit for rewards plus platform commission.

**terminate-campaign-early**
```clarity
(terminate-campaign-early (campaign-identifier uint))
```
Allows artists to end their campaigns before expiration and receive refunds for unused rewards.

### Fan Participation

**submit-campaign-activity**
```clarity
(submit-campaign-activity (campaign-identifier uint) (evidence-hash (buff 32)))
```
Fans submit proof of activity completion. For automatic campaigns, rewards are distributed immediately. For manual verification campaigns, submission awaits artist approval.

**approve-participant-activity**
```clarity
(approve-participant-activity (participant-wallet principal) (campaign-identifier uint) (activity-sequence-number uint))
```
Artists approve fan submissions for manually verified campaigns, triggering reward distribution.

### Administrative Functions

**grant-artist-verification**
```clarity
(grant-artist-verification (artist-wallet principal))
```
Platform admin grants verified status to artists.

**adjust-commission-rate**
```clarity
(adjust-commission-rate (new-commission-percentage uint))
```
Platform admin adjusts commission rate (maximum 20%).

**withdraw-platform-earnings**
```clarity
(withdraw-platform-earnings)
```
Platform admin withdraws accumulated commission revenue.

## Read-Only Functions

**fetch-artist-profile**
Returns artist profile information for a given wallet.

**fetch-fan-profile**
Returns fan profile information for a given wallet.

**fetch-campaign-details**
Returns complete campaign information by campaign ID.

**fetch-participation-record**
Returns a fan's activity record for a specific campaign.

**fetch-verification-status**
Returns verification status for a specific activity submission.

**fetch-platform-metrics**
Returns platform-wide statistics including user counts and revenue.

**check-campaign-active-status**
Checks if a campaign is currently accepting submissions.

**calculate-campaign-time-remaining**
Returns remaining blocks until campaign expiration.

## Campaign Parameters

### Limits and Constraints
- Campaign duration: 24 to 8,760 blocks
- Reward per activity: 1 to 1,000,000 STX
- Maximum campaign ID: 1,000,000
- Maximum activities per participant: 1,000
- Platform commission: 5% (adjustable up to 20%)

## Error Codes

- ERR-UNAUTHORIZED-ACCESS (u100): Caller lacks required permissions
- ERR-ARTIST-PROFILE-NOT-FOUND (u101): Artist profile does not exist
- ERR-CAMPAIGN-DOES-NOT-EXIST (u102): Campaign ID not found
- ERR-CAMPAIGN-TIME-EXPIRED (u103): Campaign has expired
- ERR-CAMPAIGN-IS-INACTIVE (u104): Campaign is not active
- ERR-INSUFFICIENT-REWARD-BALANCE (u105): Not enough rewards remaining
- ERR-REWARD-ALREADY-CLAIMED (u106): Activity already completed or verified
- ERR-INVALID-ENGAGEMENT-TYPE (u107): Invalid activity category
- ERR-INVALID-AMOUNT-PROVIDED (u108): Amount outside valid range
- ERR-CAMPAIGN-ID-EXISTS (u109): Campaign ID already in use
- ERR-INVALID-DURATION-SPECIFIED (u110): Duration outside valid range
- ERR-FAN-PROFILE-NOT-FOUND (u111): Fan profile does not exist
- ERR-PROFILE-ALREADY-EXISTS (u112): Profile already created for this wallet
- ERR-VERIFICATION-FAILED (u113): Activity verification failed
- ERR-INVALID-INPUT-DATA (u114): Invalid input parameters

## Usage Example

### Artist Workflow
1. Create artist profile with display name and genre
2. Launch campaign with reward parameters and budget
3. Monitor fan submissions
4. Approve activities (if manual verification enabled)
5. Terminate campaign early if needed

### Fan Workflow
1. Create fan profile with unique handle
2. Browse available campaigns
3. Complete campaign activities
4. Submit proof of completion with evidence hash
5. Receive STX rewards automatically or after approval
6. Build trust score through consistent participation

## Security Considerations

- All profiles are tied to unique wallet addresses
- Artists can only manage their own campaigns
- Fans can only submit activities for active campaigns
- Platform functions restricted to administrator
- Commission rates capped at 20%
- Evidence hashes required for activity submissions
- Comprehensive input validation on all functions

## Platform Economics

The platform charges a commission on campaign budgets, calculated at launch time. This commission is stored in the contract and can be withdrawn by the platform administrator. The commission model ensures platform sustainability while keeping costs transparent for artists.