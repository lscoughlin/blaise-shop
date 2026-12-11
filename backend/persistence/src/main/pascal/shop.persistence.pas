unit Shop.Persistence;

interface

uses Shop.Repository;

type
  IOwner = interface(IPersistable)
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetFirstName: string; procedure SetFirstName(const Value: string);
    function GetLastName: string; procedure SetLastName(const Value: string);
    function GetAddress: string; procedure SetAddress(const Value: string);
    function GetCity: string; procedure SetCity(const Value: string);
    function GetTelephone: string; procedure SetTelephone(const Value: string);
    property Id: Int64 read GetId write SetId;
    property FirstName: string read GetFirstName write SetFirstName;
    property LastName: string read GetLastName write SetLastName;
    property Address: string read GetAddress write SetAddress;
    property City: string read GetCity write SetCity;
    property Telephone: string read GetTelephone write SetTelephone;
  end;
  IPet = interface(IPersistable)
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetOwnerId: Int64; procedure SetOwnerId(Value: Int64);
    function GetTypeId: Int64; procedure SetTypeId(Value: Int64);
    function GetName: string; procedure SetName(const Value: string);
    function GetBirthDate: string; procedure SetBirthDate(const Value: string);
    function BirthDateIsNull: Boolean; procedure ClearBirthDate;
    property Id: Int64 read GetId write SetId;
    property OwnerId: Int64 read GetOwnerId write SetOwnerId;
    property TypeId: Int64 read GetTypeId write SetTypeId;
    property Name: string read GetName write SetName;
    property BirthDate: string read GetBirthDate write SetBirthDate;
  end;
  IVisit = interface(IPersistable)
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetPetId: Int64; procedure SetPetId(Value: Int64);
    function GetDate: string; procedure SetDate(const Value: string);
    function GetDescription: string; procedure SetDescription(const Value: string);
    property Id: Int64 read GetId write SetId;
    property PetId: Int64 read GetPetId write SetPetId;
    property Date: string read GetDate write SetDate;
    property Description: string read GetDescription write SetDescription;
  end;
  IPetType = interface(IPersistable)
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetName: string; procedure SetName(const Value: string);
    property Id: Int64 read GetId write SetId;
    property Name: string read GetName write SetName;
  end;
  IVet = interface(IPersistable)
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetFirstName: string; procedure SetFirstName(const Value: string);
    function GetLastName: string; procedure SetLastName(const Value: string);
    property Id: Int64 read GetId write SetId;
    property FirstName: string read GetFirstName write SetFirstName;
    property LastName: string read GetLastName write SetLastName;
  end;
  ISpecialty = interface(IPersistable)
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetName: string; procedure SetName(const Value: string);
    property Id: Int64 read GetId write SetId;
    property Name: string read GetName write SetName;
  end;
  TOwnerArray = array of IOwner;
  TPetArray = array of IPet;
  TVisitArray = array of IVisit;
  TPetTypeArray = array of IPetType;
  TVetArray = array of IVet;
  TSpecialtyArray = array of ISpecialty;
  IOwnerRepository = interface
    procedure Insert(const Entity: IOwner); procedure Update(const Entity: IOwner); procedure Delete(const Entity: IOwner);
    function FindById(Id: Int64): IOwner;
    function FindByLastName(const Prefix: string): TOwnerArray;
  end;
  IPetRepository = interface
    procedure Insert(const Entity: IPet); procedure Update(const Entity: IPet); procedure Delete(const Entity: IPet);
    function FindByOwnerAndId(OwnerId, PetId: Int64): IPet;
    function FindByOwner(OwnerId: Int64): TPetArray;
    function FindByOwnerPrefix(const Prefix: string): TPetArray;
  end;
  IVisitRepository = interface
    procedure Insert(const Entity: IVisit); procedure Update(const Entity: IVisit); procedure Delete(const Entity: IVisit);
    function FindByPet(PetId: Int64): TVisitArray;
    function FindByOwner(OwnerId: Int64): TVisitArray;
    function FindByOwnerPrefix(const Prefix: string): TVisitArray;
  end;
  IPetTypeRepository = interface
    procedure Insert(const Entity: IPetType); procedure Update(const Entity: IPetType); procedure Delete(const Entity: IPetType);
    function FindById(Id: Int64): IPetType;
    function FindAll: TPetTypeArray;
  end;
  IVetRepository = interface
    procedure Insert(const Entity: IVet); procedure Update(const Entity: IVet); procedure Delete(const Entity: IVet);
    function FindAll: TVetArray;
    function FindSpecialties(VetId: Int64): TSpecialtyArray;
  end;

function NewOwner: IOwner;
function NewOwnerRepository: IOwnerRepository;
function NewPet: IPet;
function NewPetRepository: IPetRepository;
function NewVisit: IVisit;
function NewVisitRepository: IVisitRepository;
function NewVet: IVet;
function NewVetRepository: IVetRepository;
procedure RegisterShopRepositories(const Service: TPersistenceService); overload;
procedure RegisterShopRepositories(const Service: TPersistenceService;
  const Owners: IOwnerRepository; const Pets: IPetRepository; const Visits: IVisitRepository;
  const Types: IPetTypeRepository; const Vets: IVetRepository); overload;
function NewPetType: IPetType;
function NewPetTypeRepository: IPetTypeRepository;
function OwnerRepositoryEntry(const Repository: IOwnerRepository): TRepositoryEntry;
function PetRepositoryEntry(const Repository: IPetRepository): TRepositoryEntry;
function VisitRepositoryEntry(const Repository: IVisitRepository): TRepositoryEntry;
function PetTypeRepositoryEntry(const Repository: IPetTypeRepository): TRepositoryEntry;
function VetRepositoryEntry(const Repository: IVetRepository): TRepositoryEntry;

implementation

uses Shop.Persistence.Owners, Shop.Persistence.Pets, Shop.Persistence.Visits,
  Shop.Persistence.PetTypes, Shop.Persistence.Vets;

function NewOwner: IOwner;
begin
  Result := Shop.Persistence.Owners.NewOwner();
end;

function NewOwnerRepository: IOwnerRepository;
begin
  Result := Shop.Persistence.Owners.NewOwnerRepository();
end;

function NewPet: IPet;
begin
  Result := Shop.Persistence.Pets.NewPet();
end;

function NewPetRepository: IPetRepository;
begin
  Result := Shop.Persistence.Pets.NewPetRepository();
end;

function NewVisit: IVisit;
begin
  Result := Shop.Persistence.Visits.NewVisit();
end;

function NewVisitRepository: IVisitRepository;
begin
  Result := Shop.Persistence.Visits.NewVisitRepository();
end;

function NewPetType: IPetType;
begin
  Result := Shop.Persistence.PetTypes.NewPetType();
end;

function NewPetTypeRepository: IPetTypeRepository;
begin
  Result := Shop.Persistence.PetTypes.NewPetTypeRepository();
end;

function NewVet: IVet;
begin
  Result := Shop.Persistence.Vets.NewVet();
end;

function NewVetRepository: IVetRepository;
begin
  Result := Shop.Persistence.Vets.NewVetRepository();
end;

function OwnerRepositoryEntry(const Repository: IOwnerRepository): TRepositoryEntry;
begin
  Result := Shop.Persistence.Owners.OwnerRepositoryEntry(Repository);
end;

function PetRepositoryEntry(const Repository: IPetRepository): TRepositoryEntry;
begin
  Result := Shop.Persistence.Pets.PetRepositoryEntry(Repository);
end;

function VisitRepositoryEntry(const Repository: IVisitRepository): TRepositoryEntry;
begin
  Result := Shop.Persistence.Visits.VisitRepositoryEntry(Repository);
end;

function PetTypeRepositoryEntry(const Repository: IPetTypeRepository): TRepositoryEntry;
begin
  Result := Shop.Persistence.PetTypes.PetTypeRepositoryEntry(Repository);
end;

function VetRepositoryEntry(const Repository: IVetRepository): TRepositoryEntry;
begin
  Result := Shop.Persistence.Vets.VetRepositoryEntry(Repository);
end;

procedure RegisterShopRepositories(const Service: TPersistenceService;
  const Owners: IOwnerRepository; const Pets: IPetRepository; const Visits: IVisitRepository;
  const Types: IPetTypeRepository; const Vets: IVetRepository);
begin
  if (Owners = nil) or (Pets = nil) or (Visits = nil) or (Types = nil) or (Vets = nil) then
    raise ERepositoryRegistration.Create('Cannot register nil shop repositories');
  Service.RegisterEntry(OwnerRepositoryEntry(Owners));
  Service.RegisterEntry(PetRepositoryEntry(Pets));
  Service.RegisterEntry(VisitRepositoryEntry(Visits));
  Service.RegisterEntry(PetTypeRepositoryEntry(Types));
  Service.RegisterEntry(VetRepositoryEntry(Vets));
end;

procedure RegisterShopRepositories(const Service: TPersistenceService);
begin
  RegisterShopRepositories(Service, NewOwnerRepository(), NewPetRepository(), NewVisitRepository(), NewPetTypeRepository(), NewVetRepository());
end;

end.
