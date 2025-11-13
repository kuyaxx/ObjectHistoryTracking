/**
 * Service class for Object History Tracking
 * Provides Flow-invocable methods to initiate object tracking
 * Acts as a bridge between Flows and the core tracking logic
 */
global with sharing class ObjectHistoryTrackingService {

    /**
     * Invocable method for Flows to trigger object history tracking
     * @param trackingParams List containing tracking parameters (expects single element)
     */
    @InvocableMethod(label='Object History Tracking Service')
    public static void objectTracking(List<trackingParamsWrapper> trackingParams) {
        trackingParamsWrapper trackingParam = trackingParams[0];

        // Serialize sObject payloads to JSON strings, handling null values
        String sNewPayload = (trackingParam.newPayload ==  null) ? '{}' : JSON.serialize(trackingParam.newPayload);
        String sOldPayload = (trackingParam.oldPayload ==  null) ? '{}' : JSON.serialize(trackingParam.oldPayload);

        // Delegate to the core tracking method
        objectTracking(trackingParam.mode, trackingParam.objectAPI, trackingParam.parentFieldAPI, trackingParam.descFieldAPI, sNewPayload, sOldPayload, trackingParam.fieldSetAPI);
    }

    /**
     * Core method to initiate object tracking by publishing platform events
     * @param mode Operation type: INSERT, UPDATE, or DELETE
     * @param objectAPI API name of the object to track
     * @param parentFieldAPI API name of parent relationship field (optional)
     * @param descFieldAPI API name of field to use for description (optional)
     * @param newPayload JSON string of new record data
     * @param oldPayload JSON string of old record data
     * @param fieldSetAPI API name of field set defining tracked fields
     */
    public static void objectTracking(String mode, String objectAPI, String parentFieldAPI, String descFieldAPI, String newPayload, String oldPayload, String fieldSetAPI) {
        // Publish platform event to trigger asynchronous tracking
        ObjectHistoryTrackingHelper.PublishObjectTrackingEvent(mode, objectAPI, parentFieldAPI, descFieldAPI, newPayload, oldPayload, fieldSetAPI);
    }

    /**
     * Wrapper class for Flow invocable parameters
     * Defines the structure of parameters passed from Flows
     */
    global class trackingParamsWrapper {
        @InvocableVariable(label='Operation Mode')
        global String mode;

        @InvocableVariable(label='Object API Name')
        global String objectAPI;

        @InvocableVariable(label='Parent Field API')
        global String parentFieldAPI;

        @InvocableVariable(label='Description Field API')
        global String descFieldAPI;

        @InvocableVariable(label='New Record Payload')
        global SObject newPayload;

        @InvocableVariable(label='Old Record Payload')
        global SObject oldPayload;

        @InvocableVariable(label='Field Set API Name')
        global String fieldSetAPI;
    }
}