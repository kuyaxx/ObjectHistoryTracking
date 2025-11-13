# Object History Tracking for Salesforce

A lightweight, configurable framework to overcome Salesforce's out-of-the-box field history tracking limitations. This solution provides comprehensive field-level change tracking using Flows, Platform Events, and Field Sets for easy configuration.

## Features

- **Flexible Configuration**: Use Field Sets to define which fields to track without code changes
- **Asynchronous Processing**: Leverages Platform Events for scalable, non-blocking tracking
- **Flow Integration**: Easy integration with Salesforce Flows for trigger-based tracking
- **Multi-Object Support**: Track changes on any Salesforce object
- **Operation Types**: Supports INSERT, UPDATE, and DELETE operations
- **Parent Relationship Tracking**: Optionally track changes on related parent records
- **Custom Descriptions**: Include contextual descriptions from record fields
- **Duplicate Prevention**: Built-in deduplication using unique keys
- **Permission Management**: Includes permission set for secure access

## What's Included

### Core Components
- **ObjectHistoryTracking__c**: Custom object to store field change history
- **ObjectHistoryTrackingEvent__e**: Platform Event for asynchronous processing
- **Apex Classes**:
  - `ObjectHistoryTrackingService`: Flow-invocable service methods
  - `ObjectHistoryTrackingHelper`: Core tracking logic and utilities
  - `ObjectHistoryTrackingHelperTest`: Comprehensive test coverage
- **Flows**:
  - `ObjectHistoryTrackingEvent_Subscribe`: Platform events subscription
- **Permission Set**: `ObjectHistoryTracking` for user access
- **Tab and Layout**: User interface for viewing tracking history

### Sample Implementation
- **Case Object Configuration**: Complete sample setup for Case tracking
- **Flows**:
  - `Case_ObjectHistoryTracking_INSERT_UPDATE`: Triggers on Case create/update
  - `Case_ObjectHistoryTracking_DELETE`: Triggers on Case delete
- **Field Sets**:
  - `Field_History_Tracking`: Fields to track on insert/update
  - `Field_History_Tracking_Delete`: Fields to track on delete

## Installation

### Prerequisites
- Salesforce org with API version 65.0 or higher
- Salesforce CLI installed
- Access to deploy metadata

### Deploy to Your Org

1. Clone this repository:
   ```bash
   git clone https://github.com/yourusername/ObjectHistoryTracking.git
   cd ObjectHistoryTracking
   ```

2. Authenticate with your Salesforce org:
   ```bash
   sf org login web
   ```

3. Deploy the metadata:
   ```bash
   sf project deploy start
   ```

4. Assign the permission set to users:
   ```bash
   sf org assign permset --name ObjectHistoryTracking --target-org your-org-alias
   ```

## Usage

### Basic Setup

1. **Configure Field Sets**: Create field sets on your target objects defining which fields to track
2. **Create Flows**: Build record-triggered flows that call the Object History Tracking Service
3. **Set Parameters**:
   - **Operation Mode**: INSERT, UPDATE, or DELETE
   - **Object API Name**: The object being tracked
   - **Field Set API Name**: Your configured field set
   - **Parent Field API** (optional): Relationship field for parent tracking
   - **Description Field API** (optional): Field to use for record descriptions

### Sample Flow Configuration

For the included Case sample:

1. Create a record-triggered flow on Case
2. Add an action element calling "Object History Tracking Service"
3. Configure the input parameters:
   - Mode: `{!$Record._TriggeringMode}` (for insert/update) or "DELETE"
   - Object API: "Case"
   - Field Set API: "Field_History_Tracking" or "Field_History_Tracking_Delete"
   - New/Old Payload: `{!$Record}` and `{!$Record._Prior}`

### Viewing History

- Access the Object History Tracking tab
- Filter by Object Name, Record ID, or Parent ID
- View detailed field-level changes with timestamps

## Architecture

```
Flow Trigger → ObjectHistoryTrackingService → Platform Event → ObjectHistoryTrackingHelper → ObjectHistoryTracking__c Records
```

- **Flows** handle the trigger logic and data collection
- **Platform Events** enable asynchronous, scalable processing
- **Field Sets** provide configuration-driven field selection
- **Apex Classes** manage the core tracking logic and data persistence

## Limitations

- Field values are truncated to 255 characters
- System fields like LastModifiedDate are automatically excluded
- Requires Flow execution context for optimal performance

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Submit a pull request

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Support

For issues and questions, please create an issue in this repository.
