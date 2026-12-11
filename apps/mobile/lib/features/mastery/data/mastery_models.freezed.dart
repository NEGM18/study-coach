// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'mastery_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$MasteryDto {

 int get topicId; double get mastery; DateTime get updatedAt;
/// Create a copy of MasteryDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MasteryDtoCopyWith<MasteryDto> get copyWith => _$MasteryDtoCopyWithImpl<MasteryDto>(this as MasteryDto, _$identity);

  /// Serializes this MasteryDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as MasteryDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is MasteryDto&&(identical(other.topicId, _this.topicId) || other.topicId == _this.topicId)&&(identical(other.mastery, _this.mastery) || other.mastery == _this.mastery)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as MasteryDto;
  return Object.hash(runtimeType,_this.topicId,_this.mastery,_this.updatedAt);
}

@override
String toString() {
  final _this = this as MasteryDto;
  return 'MasteryDto(topicId: ${_this.topicId}, mastery: ${_this.mastery}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $MasteryDtoCopyWith<$Res>  {
  factory $MasteryDtoCopyWith(MasteryDto value, $Res Function(MasteryDto) _then) = _$MasteryDtoCopyWithImpl;
@useResult
$Res call({
 int topicId, double mastery, DateTime updatedAt
});




}
/// @nodoc
class _$MasteryDtoCopyWithImpl<$Res>
    implements $MasteryDtoCopyWith<$Res> {
  _$MasteryDtoCopyWithImpl(this._self, this._then);

  final MasteryDto _self;
  final $Res Function(MasteryDto) _then;

/// Create a copy of MasteryDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? topicId = null,Object? mastery = null,Object? updatedAt = null,}) {
  return _then(MasteryDto(
topicId: null == topicId ? _self.topicId : topicId // ignore: cast_nullable_to_non_nullable
as int,mastery: null == mastery ? _self.mastery : mastery // ignore: cast_nullable_to_non_nullable
as double,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [MasteryDto].
extension MasteryDtoPatterns on MasteryDto {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _MasteryDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _MasteryDto() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _MasteryDto value)  $default,){
final _that = this;
switch (_that) {
case _MasteryDto():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _MasteryDto value)?  $default,){
final _that = this;
switch (_that) {
case _MasteryDto() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int topicId,  double mastery,  DateTime updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _MasteryDto() when $default != null:
return $default(_that.topicId,_that.mastery,_that.updatedAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int topicId,  double mastery,  DateTime updatedAt)  $default,) {final _that = this;
switch (_that) {
case _MasteryDto():
return $default(_that.topicId,_that.mastery,_that.updatedAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int topicId,  double mastery,  DateTime updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _MasteryDto() when $default != null:
return $default(_that.topicId,_that.mastery,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(fieldRename: FieldRename.snake)
class _MasteryDto extends MasteryDto {
  const _MasteryDto({required this.topicId, required this.mastery, required this.updatedAt}): super._();
  factory _MasteryDto.fromJson(Map<String, dynamic> json) => _$MasteryDtoFromJson(json);

@override final  int topicId;
@override final  double mastery;
@override final  DateTime updatedAt;

/// Create a copy of MasteryDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MasteryDtoCopyWith<_MasteryDto> get copyWith => __$MasteryDtoCopyWithImpl<_MasteryDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$MasteryDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _MasteryDto&&(identical(other.topicId, topicId) || other.topicId == topicId)&&(identical(other.mastery, mastery) || other.mastery == mastery)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,topicId,mastery,updatedAt);
}

@override
String toString() {
    return 'MasteryDto(topicId: $topicId, mastery: $mastery, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$MasteryDtoCopyWith<$Res> implements $MasteryDtoCopyWith<$Res> {
  factory _$MasteryDtoCopyWith(_MasteryDto value, $Res Function(_MasteryDto) _then) = __$MasteryDtoCopyWithImpl;
@override @useResult
$Res call({
 int topicId, double mastery, DateTime updatedAt
});




}
/// @nodoc
class __$MasteryDtoCopyWithImpl<$Res>
    implements _$MasteryDtoCopyWith<$Res> {
  __$MasteryDtoCopyWithImpl(this._self, this._then);

  final _MasteryDto _self;
  final $Res Function(_MasteryDto) _then;

/// Create a copy of MasteryDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? topicId = null,Object? mastery = null,Object? updatedAt = null,}) {
  return _then(_MasteryDto(
topicId: null == topicId ? _self.topicId : topicId // ignore: cast_nullable_to_non_nullable
as int,mastery: null == mastery ? _self.mastery : mastery // ignore: cast_nullable_to_non_nullable
as double,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}

// dart format on
