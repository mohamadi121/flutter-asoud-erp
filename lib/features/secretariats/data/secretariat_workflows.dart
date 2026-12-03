abstract interface class SecretariatWorkflowsRepository {
  Future<Map> workflowLinks(
      String company, String id, String search, String direction, int start);
  Future<Map> workflowChoices(
      String company, String id, String search, int start);
  Future<Map> workflowContext(String company, String id, String definition);
  Future<void> saveWorkflowLink(
      String company,
      String id,
      String definition,
      String stage,
      String revision,
      String direction,
      String policy,
      String? register,
      String requestKey);
}

abstract interface class SecretariatRecoveryDesignRepository {
  Future<Map> recoveryPeople(String company, String id, String definition,
      String stage, String search, int start);
  Future<void> saveWorkflowLinkWithRecovery(
      String company,
      String id,
      String definition,
      String stage,
      String revision,
      String direction,
      String policy,
      String? register,
      String requestKey,
      Map<String, Object> recoveryPolicy);
}
