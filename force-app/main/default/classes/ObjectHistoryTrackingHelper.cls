/**
 * Helper class for Object History Tracking functionality
 * Handles the core logic for tracking field changes on Salesforce objects
 * Uses Platform Events for asynchronous processing and field sets for configuration
 */
public without sharing class ObjectHistoryTrackingHelper {
	// Static collections for caching record type and parent ID mappings
	private static Map<Id, Id> mapParentRT = new Map<Id, Id>();
	private static Set<Id> setParentId = new Set<Id>();

	// Instance variables for tracking configuration
	private String trackingMode, sObjName, sDesc, sDesc2;
	private List<sObject> lNewTrigger;
	private Map<Id, sObject> mOldTrigger;
	private Map<String, List<Schema.FieldSetMember>> mTrackedFields;
	private List<Schema.FieldSetMember> lTrackedFields;
	private Map<String, Schema.SObjectField> mapObjSchema;

	/**
	 * Invocable method called by Platform Events to process object history tracking
	 * @param ohtEvent List of Object History Tracking Events to process
	 */
	@InvocableMethod(label='Object History Tracking Event')
	public static void CreateObjectHistoryTracking(List<ObjectHistoryTrackingEvent__e> ohtEvent) {
		List<Schema.FieldSetMember> lTrackFields = new List<Schema.FieldSetMember>();

		try {
			for(ObjectHistoryTrackingEvent__e fOHT :ohtEvent) {
				// Deserialize JSON payloads to sObject lists based on operation mode
				List<sObject> lNewRecords = (fOHT.Mode__c == 'DELETE') ? New List<sObject>() : convertJsonToSObject('[' + fOHT.ObjectListNew__c + ']');
				List<sObject> lOldRecords = (fOHT.Mode__c == 'INSERT') ? New List<sObject>() : convertJsonToSObject('[' + fOHT.ObjectListOld__c + ']');
				String sParentField = (fOHT.ParentField__c == null) ? '' : fOHT.ParentField__c;

				// Get the configured field set for tracking
				lTrackFields = getFieldSet(fOHT.FieldSet__c, fOHT.ObjectName__c);

				// Route to appropriate tracking method based on operation type
				Switch on fOHT.Mode__c {
					when 'INSERT' {
						TrackInsert(fOHT.ObjectName__c, sParentField, fOHT.Description__c, lNewRecords, lTrackFields);
					}
					when 'UPDATE' {
						TrackUpdate(fOHT.ObjectName__c, sParentField, fOHT.Description__c, lNewRecords, lOldRecords, lTrackFields);
					}
					when 'DELETE' {
						TrackDelete(fOHT.ObjectName__c, sParentField, fOHT.Description__c, lOldRecords, lTrackFields);
					}
				}
			}
		} catch (Exception e) {
			// Only retry so many times, before giving up (thus avoid disabling the trigger)
			if (EventBus.TriggerContext.currentContext().retries < 6) {
				throw new EventBus.RetryableException(e.getMessage());
			}
		}
	}

	/**
	 * Publishes object tracking events, using async processing when possible
	 * @param mode Operation type (INSERT, UPDATE, DELETE)
	 * @param objectAPI API name of the object being tracked
	 * @param parentFieldAPI API name of parent relationship field
	 * @param descFieldAPI API name of field to use for description
	 * @param newPayload JSON string of new record data
	 * @param oldPayload JSON string of old record data
	 * @param fieldSetAPI API name of field set defining tracked fields
	 */
	public static void PublishObjectTrackingEvent(String mode, String objectAPI, String parentFieldAPI, String descFieldAPI, String newPayload, String oldPayload, String fieldSetAPI) {
		if (!System.isFuture() && !System.isBatch()) {
			PublishObjectTrackingEventAsync(mode, objectAPI, parentFieldAPI, descFieldAPI, newPayload, oldPayload, fieldSetAPI);
		} else {
			PublishObjectTrackingEventSync(mode, objectAPI, parentFieldAPI, descFieldAPI, newPayload, oldPayload, fieldSetAPI);
		}
	}

	/**
	 * Asynchronous wrapper for publishing events using @future
	 */
	@Future
	public static void PublishObjectTrackingEventAsync(String mode, String objectAPI, String parentFieldAPI, String descFieldAPI, String newPayload, String oldPayload, String fieldSetAPI) {
		PublishObjectTrackingEventSync(mode, objectAPI, parentFieldAPI, descFieldAPI, newPayload, oldPayload, fieldSetAPI);
	}

	/**
	 * Synchronously publishes the platform event
	 */
	public static void PublishObjectTrackingEventSync(String mode, String objectAPI, String parentFieldAPI, String descFieldAPI, String newPayload, String oldPayload, String fieldSetAPI) {
		ObjectHistoryTrackingEvent__e eOHT = new ObjectHistoryTrackingEvent__e();

		eOHT.Mode__c = mode;
		eOHT.ObjectName__c = objectAPI;
		eOHT.ParentField__c = parentFieldAPI;
		eOHT.Description__c = descFieldAPI;
		eOHT.ObjectListNew__c = newPayload;
		eOHT.ObjectListOld__c = oldPayload;
		eOHT.FieldSet__c = fieldSetAPI;

		// Publish the platform event
		Database.SaveResult sr = EventBus.publish(eOHT);
	}
	
	/**
	 * Utility method to deserialize JSON string to sObject list
	 * @param sJson JSON string containing sObject data
	 * @return List of deserialized sObjects
	 */
	public static List<sObject> convertJsonToSObject(String sJson) {
		return (List<sObject>)JSON.deserialize(sJson, List<sObject>.class);
	}

	/**
	 * Retrieves field set members for a given object and field set
	 * @param fieldSetName API name of the field set
	 * @param ObjectName API name of the object
	 * @return List of Schema.FieldSetMember objects
	 */
	public static List<Schema.FieldSetMember> getFieldSet(String fieldSetName, String ObjectName) {
		Map<String, Schema.SObjectType> GlobalDescribeMap = Schema.getGlobalDescribe();
		Schema.SObjectType SObjectTypeObj = GlobalDescribeMap.get(ObjectName);
		Schema.DescribeSObjectResult DescribeSObjectResultObj = SObjectTypeObj.getDescribe();

		Schema.FieldSet fieldSetObj = DescribeSObjectResultObj.FieldSets.getMap().get(fieldSetName);

		return fieldSetObj.getFields();
	}
	
	/**
	 * Tracks field changes for INSERT operations
	 * Creates tracking records for all configured fields in the field set
	 * @param sObjName API name of the object being tracked
	 * @param sParentField API name of parent relationship field
	 * @param sDesc API name of field to use for description
	 * @param lNewTrigger List of newly inserted records
	 * @param lTrackedFields Field set members defining which fields to track
	 */
	public static void TrackInsert(String objectName, String parentFieldApi, String descriptionFieldApi, List<sObject> newRecords, List<Schema.FieldSetMember> trackedFields) {
		if (trackedFields.isEmpty()) return;

		List<ObjectHistoryTracking__c> trackingRecords = new List<ObjectHistoryTracking__c>();

		for (sObject newRecord : newRecords) {
			for (Schema.FieldSetMember fieldSetMember : trackedFields) {
				ObjectHistoryTracking__c trackingRecord = new ObjectHistoryTracking__c();

				String fieldApiName = fieldSetMember.getFieldPath();
				String fieldLabel = String.valueOf(fieldSetMember.getLabel()).unescapeHtml4();
				String fieldValue = String.valueOf(newRecord.get(fieldApiName));
				String parentId = (parentFieldApi == '') ? '' : (String)newRecord.get(parentFieldApi);

				// Skip system fields that shouldn't be tracked
				if (fieldApiName == 'LastModifiedDate')
					continue;

				// Truncate values that exceed field length
				if (fieldValue != null && fieldValue.length() > 255)
					fieldValue = fieldValue.substring(0, 255);

				// Populate tracking record with field change details
				trackingRecord.Action__c = 'INSERT';
				trackingRecord.ObjectName__c = objectName;
				trackingRecord.RecordId__c = (String)newRecord.Id;
				trackingRecord.ParentId__c = parentId;
				trackingRecord.FieldLabel__c = fieldLabel;
				trackingRecord.FieldName__c = fieldApiName;
				trackingRecord.OldValue__c = fieldValue; // For inserts, old value equals new value
				trackingRecord.NewValue__c = fieldValue;
				trackingRecord.OldLastModifiedDate__c = Datetime.valueOf(newRecord.get('LastModifiedDate'));
				trackingRecord.UniqueKey__c = String.valueOf(newRecord.get('LastModifiedDate')) + trackingRecord.RecordId__c + 'INSERT' + objectName + fieldApiName;

				// Set description from configured field if available
				trackingRecord.Description__c = (descriptionFieldApi != '' && descriptionFieldApi != null) ? String.valueOf(newRecord.get(descriptionFieldApi)) : '';

				trackingRecords.add(trackingRecord);
			}
		}

		if (!trackingRecords.isEmpty()) {
			CreateTracking(trackingRecords);
		}
	}
	
	/**
	 * Tracks field changes for UPDATE operations
	 * Only creates tracking records when field values have actually changed
	 * @param sObjName API name of the object being tracked
	 * @param sParentField API name of parent relationship field
	 * @param sDesc API name of field to use for description
	 * @param lNewTrigger List of updated records (new values)
	 * @param lOldTrigger List of records before update (old values)
	 * @param lTrackedFields Field set members defining which fields to track
	 */
	public static void TrackUpdate(String sObjName, String sParentField, String sDesc, List<sObject> lNewTrigger, List<sObject> lOldTrigger, List<Schema.FieldSetMember> lTrackedFields) {
		if (lTrackedFields.isEmpty()) return;

		List<ObjectHistoryTracking__c> oObjectHistoryTracking = new List<ObjectHistoryTracking__c>();

		for (sObject newTrackedObject :lNewTrigger) {
			final sObject oldTrackedObject = lOldTrigger[0];

			for(Schema.FieldSetMember fsm :lTrackedFields) {
				final ObjectHistoryTracking__c tTracking = new ObjectHistoryTracking__c();

				String fieldNameAPI  = fsm.getFieldPath();
				String fieldLabel = fsm.getLabel();
				String parentId  = (sParentField == '') ? '' : (String)newTrackedObject.get(sParentField);

				// Skip if field value hasn't changed or is a system field
				if (newTrackedObject.get(fieldNameAPI) == oldTrackedObject.get(fieldNameAPI) || fieldNameAPI == 'LastModifiedDate')
					continue;

				String newValue = String.valueOf(newTrackedObject.get(fieldNameAPI));
				String oldValue = String.valueOf(oldTrackedObject.get(fieldNameAPI));

				// Truncate values that exceed field length
				if (newValue != null && newValue.length() > 255)
					newValue = newValue.substring(0, 255);

				if (oldValue != null && oldValue.length() > 255)
					oldValue = oldValue.substring(0, 255);

				// Populate tracking record with field change details
				tTracking.Action__c = 'UPDATE';
				tTracking.ObjectName__c = sObjName;
				tTracking.RecordId__c = (String)newTrackedObject.Id;
				tTracking.ParentId__c = parentId;
				tTracking.FieldLabel__c = fieldLabel;
				tTracking.FieldName__c = fieldNameAPI;
				tTracking.OldValue__c = (oldValue == null) ? '' : oldValue;
				tTracking.NewValue__c  = (newValue == null) ? '' : newValue;
				tTracking.OldLastModifiedDate__c = Datetime.valueOf(oldTrackedObject.get('LastModifiedDate'));
				tTracking.NewLastModifiedDate__c = Datetime.valueOf(newTrackedObject.get('LastModifiedDate'));
				tTracking.UniqueKey__c = String.valueOf(newTrackedObject.get('LastModifiedDate')) + tTracking.RecordId__c + 'UPDATE' + sObjName + fieldNameAPI;

				// Set description from configured field if available
				tTracking.Description__c = (sDesc != '' && sDesc != null) ? String.valueOf(newTrackedObject.get(sDesc)) : '';

				oObjectHistoryTracking.add(tTracking);
			}
		}

		CreateTracking(oObjectHistoryTracking);
	}

	/**
	 * Tracks field values for DELETE operations
	 * Captures the final state of all tracked fields before deletion
	 * @param sObjName API name of the object being tracked
	 * @param sParentField API name of parent relationship field
	 * @param sDesc API name of field to use for description
	 * @param lOldTrigger List of records being deleted
	 * @param lTrackedFields Field set members defining which fields to track
	 */
	public static void TrackDelete(String sObjName, String sParentField, String sDesc, List<sObject> lOldTrigger, List<Schema.FieldSetMember> lTrackedFields) {
		if (lTrackedFields.isEmpty()) return;

		List<ObjectHistoryTracking__c> oObjectHistoryTracking = new List<ObjectHistoryTracking__c>();

		for (sObject oldTrackedObject :lOldTrigger) {
			for(Schema.FieldSetMember fsm :lTrackedFields) {
				final ObjectHistoryTracking__c tTracking = new ObjectHistoryTracking__c();

				String fieldNameAPI  = fsm.getFieldPath();
				String fieldLabel = fsm.getLabel();
				String oldValue = String.valueOf(oldTrackedObject.get(fieldNameAPI));
				String parentId = (sParentField == '') ? '' : (String)oldTrackedObject.get(sParentField);

				// Skip system fields that shouldn't be tracked
				if (fieldNameAPI == 'LastModifiedDate')
					continue;

				// Truncate values that exceed field length
				if (oldValue != null && oldValue.length() > 255)
					oldValue = oldValue.substring(0, 255);

				// Populate tracking record with field details at time of deletion
				tTracking.Action__c = 'DELETE';
				tTracking.ObjectName__c = sObjName;
				tTracking.RecordId__c = (String)oldTrackedObject.Id;
				tTracking.ParentId__c = parentId;
				tTracking.FieldLabel__c = fieldLabel;
				tTracking.FieldName__c = fieldNameAPI;
				tTracking.OldValue__c = oldValue;
				tTracking.OldLastModifiedDate__c = Datetime.valueOf(oldTrackedObject.get('LastModifiedDate'));
				tTracking.UniqueKey__c = String.valueOf(oldTrackedObject.get('LastModifiedDate')) + tTracking.RecordId__c + 'DELETE' + sObjName + fieldNameAPI;

				// Set description from configured field if available
				tTracking.Description__c = (sDesc != '' && sDesc != null) ? String.valueOf(oldTrackedObject.get(sDesc)) : '';

				oObjectHistoryTracking.add(tTracking);
			}

			CreateTracking(oObjectHistoryTracking);
		}
	}

	/**
	 * Creates or updates tracking records in the database
	 * Uses upsert with UniqueKey__c to prevent duplicate tracking records
	 * @param oObjectHistoryTracking List of tracking records to insert/update
	 */
	private static void CreateTracking(List<ObjectHistoryTracking__c> oObjectHistoryTracking) {
		if(!oObjectHistoryTracking.isEmpty())
			upsert oObjectHistoryTracking UniqueKey__c;
	}
}