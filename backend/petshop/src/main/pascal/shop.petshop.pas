unit Shop.Petshop;

interface

uses Blaise.Di, Shop.Resource;

procedure BindPetshop(Routing: TRouting; Container: TContainer);

implementation

uses Shop.Persistence, Shop.Repository, Shop.Petshop.Owners, Shop.Petshop.Pets,
  Shop.Petshop.PetTypes, Shop.Petshop.Vets, Shop.Petshop.Visits, Slog.Api;

procedure BindPetshop(Routing: TRouting; Container: TContainer);
var
  Persistence: TPersistenceService;
  Owners: IOwnerRepository;
  Pets: IPetRepository;
  Visits: IVisitRepository;
  PetTypes: IPetTypeRepository;
  Vets: IVetRepository;
  Logger: TLogger;
  VisitResource, PetResource: IWebResource;
begin
  Persistence := Container.InstanceOf<TPersistenceService>();
  Owners := Container.InstanceOf<IOwnerRepository>();
  Pets := Container.InstanceOf<IPetRepository>();
  Visits := Container.InstanceOf<IVisitRepository>();
  PetTypes := Container.InstanceOf<IPetTypeRepository>();
  Vets := Container.InstanceOf<IVetRepository>();
  Logger := Container.InstanceOf<TLogger>();
  VisitResource := TVisits.Create(Persistence, Pets);
  PetResource := TPets.Create(Persistence, Owners, Pets, Visits, PetTypes, VisitResource, Logger);
  Routing.Route('', TOwners.Create(Persistence, Owners, Pets, Visits, PetTypes, PetResource, Logger));
  Routing.Route('', TPetTypes.Create(Persistence, PetTypes));
  Routing.Route('', TVets.Create(Persistence, Vets));
end;

end.
