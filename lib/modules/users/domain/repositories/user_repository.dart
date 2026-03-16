abstract class UserRepository {
  Future<Map<String, dynamic>> getUser(String uid);

  Future<List<Map<String, dynamic>>> getUsersByIds(
      List<String> ids);

  Future<void> updateUser(String uid, Map<String, dynamic> data);
}